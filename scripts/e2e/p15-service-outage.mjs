import { chromium } from "playwright";
import {
  api,
  assert,
  createOrder,
  evidence,
  FRONTEND_URL,
  getSaga,
  launchBrowser,
  openSse,
  run,
  screenshotPath,
  sql,
  waitFor,
} from "./lib.mjs";

const PRODUCT = process.env.P15_PRODUCT ?? "PROD-005";
const log = evidence("P15-payment-outage.log");
const events = [];

const stream = openSse("/api/orders/monitoring/stream", {
  onEvent: (event) => {
    if (event.event === "saga-transition") {
      events.push(event.data);
      log.log(`SSE ${event.data.orderNumber} ${event.data.status} (${event.data.currentStep})`);
    }
  },
});

const browser = await launchBrowser(chromium);
const context = await browser.newContext({ viewport: { width: 1440, height: 1200 } });
const page = await context.newPage();
let paymentStopped = false;

try {
  const before = await api(`/api/inventory/${PRODUCT}`);
  const stockBefore = before.body.stock;
  log.log(`stock inicial ${PRODUCT}=${stockBefore}`);

  await page.goto(`${FRONTEND_URL}/monitoreo`);
  await page.getByText("En vivo · SSE").waitFor({ timeout: 20000 });

  // 1. Caída del servicio de pagos.
  run("docker", ["stop", "payment-service"]);
  paymentStopped = true;
  log.log("payment-service detenido");

  await waitFor(
    async () => {
      const card = page.locator("li").filter({ hasText: "payment-service" }).first();
      return (await card.count()) > 0 && (await card.innerText()).includes("DOWN");
    },
    { label: "payment-service DOWN en el panel", timeoutMs: 30000, intervalMs: 1000 },
  );
  await page.screenshot({ path: screenshotPath("P15-panel-payment-down.png"), fullPage: true });
  log.log("el panel muestra payment-service DOWN");

  const snapshot = await api("/api/orders/monitoring/snapshot");
  const payment = snapshot.body.services.find((service) => service.name === "payment-service");
  assert(payment?.status === "DOWN", `snapshot API: payment DOWN (${payment?.detail})`);

  // 2. Operaciones simultáneas con el servicio caído.
  const maxOrderId = sql("orders_db", "SELECT coalesce(max(id), 0) FROM orders;");
  const responses = await Promise.all(
    [1, 2].map((n) =>
      createOrder(
        {
          customerName: `P15 caída ${n}`,
          customerEmail: `p15-${n}@example.invalid`,
          productCode: PRODUCT,
          quantity: 1,
        },
        `p15-${Date.now()}-${n}`,
      ),
    ),
  );
  log.log(
    `HTTP con pago caído: ${responses
      .map((response) => `${response.status} ${response.text.slice(0, 120)}`)
      .join(" | ")}`,
  );
  assert(
    responses.every((response) => response.status >= 400),
    "ninguna operación informa éxito cuando no hubo confirmación",
  );

  const orderNumbers = sql(
    "orders_db",
    `SELECT order_number FROM orders WHERE id > ${maxOrderId} ORDER BY id;`,
  )
    .split("\n")
    .filter(Boolean);
  assert(orderNumbers.length === 2, `dos pedidos registrados (${orderNumbers.join(", ")})`);

  // 3. El stream muestra la compensación real de ambos.
  await waitFor(
    () =>
      orderNumbers.every((orderNumber) =>
        events.some(
          (event) =>
            event.orderNumber === orderNumber &&
            event.terminal &&
            event.status !== "COMPLETED",
        ),
      ),
    { label: "compensación de ambos pedidos por SSE", timeoutMs: 40000, intervalMs: 500 },
  );
  for (const orderNumber of orderNumbers) {
    const saga = await getSaga(orderNumber);
    assert(
      saga.body.terminal === true && saga.body.status !== "COMPLETED",
      `Saga ${orderNumber} terminó ${saga.body.status} (no COMPLETED)`,
    );
  }

  const after = await api(`/api/inventory/${PRODUCT}`);
  assert(
    after.body.stock === stockBefore,
    `stock restaurado tras la compensación: ${stockBefore} → ${after.body.stock}`,
  );

  // 4. Recuperación.
  run("docker", ["start", "payment-service"]);
  paymentStopped = false;
  log.log("payment-service reiniciado");
  await waitFor(
    async () => {
      const card = page.locator("li").filter({ hasText: "payment-service" }).first();
      return (await card.count()) > 0 && (await card.innerText()).includes("UP");
    },
    { label: "payment-service UP en el panel", timeoutMs: 60000, intervalMs: 1000 },
  );
  await page.screenshot({ path: screenshotPath("P15-panel-recovered.png"), fullPage: true });
  log.log("el panel muestra payment-service recuperado");

  const recovered = await createOrder(
    {
      customerName: "P15 recuperación",
      customerEmail: "p15-recovery@example.invalid",
      productCode: PRODUCT,
      quantity: 1,
    },
    `p15-recovery-${Date.now()}`,
  );
  assert(recovered.status === 201, `pedido nuevo tras recuperar (HTTP ${recovered.status})`);
  const recoveredSaga = await getSaga(recovered.body.orderNumber);
  assert(
    recoveredSaga.body.status === "COMPLETED",
    `Saga del pedido nuevo COMPLETED (${recoveredSaga.body.status})`,
  );
  log.log("P15 OK: caída visible, compensación íntegra y recuperación confirmada");
} finally {
  if (paymentStopped) {
    run("docker", ["start", "payment-service"]);
  }
  stream.close();
  await browser.close();
}
