import { chromium } from "playwright";
import {
  assert,
  createOrder,
  evidence,
  FRONTEND_URL,
  launchBrowser,
  run,
  screenshotPath,
  waitFor,
} from "./lib.mjs";

const log = evidence("P14-sse-reconnect.log");
const browser = await launchBrowser(chromium);
const context = await browser.newContext({ viewport: { width: 1440, height: 1100 } });
const page = await context.newPage();
let frontendStopped = false;

try {
  await page.goto(`${FRONTEND_URL}/monitoreo`);
  await page.getByText("En vivo · SSE").waitFor({ timeout: 20000 });
  log.log("stream SSE conectado en el navegador");

  const first = await createOrder(
    {
      customerName: "P14 antes del corte",
      customerEmail: "p14-a@example.invalid",
      productCode: "PROD-004",
      quantity: 1,
    },
    `p14-a-${Date.now()}`,
  );
  assert(first.status === 201, `pedido previo creado (HTTP ${first.status})`);
  await page.getByText(first.body.orderNumber).first().waitFor({ timeout: 20000 });
  log.log(`pedido ${first.body.orderNumber} visible antes del corte`);

  // Corte real del frontend: el EventSource del navegador pierde la conexión.
  run("docker", ["stop", "frontend"]);
  frontendStopped = true;
  await waitFor(
    async () => (await page.getByText(/Reconectando|Sin conexión/).count()) > 0,
    { label: "estado de reconexión visible en la UI", timeoutMs: 30000 },
  );
  log.log("frontend detenido: la interfaz muestra el estado de reconexión");

  // Mientras el frontend está caído, el backend sigue procesando un pedido nuevo
  // (se crea por el gateway, no por el navegador).
  const missed = await createOrder(
    {
      customerName: "P14 durante el corte",
      customerEmail: "p14-b@example.invalid",
      productCode: "PROD-004",
      quantity: 1,
    },
    `p14-b-${Date.now()}`,
  );
  assert(missed.status === 201, `pedido creado durante el corte (HTTP ${missed.status})`);
  log.log(`pedido ${missed.body.orderNumber} creado mientras el frontend estaba desconectado`);

  // Al volver el frontend, EventSource reconecta con Last-Event-ID y el servidor
  // reproduce las transiciones perdidas.
  run("docker", ["start", "frontend"]);
  frontendStopped = false;
  await page.getByText(missed.body.orderNumber).first().waitFor({ timeout: 45000 });
  log.log("reconectado: el pedido perdido apareció por replay de Last-Event-ID");
  await page.screenshot({ path: screenshotPath("P14-sse-reconnect.png"), fullPage: true });
  log.log("P14 OK: corte, reconexión y recuperación del estado real");
} finally {
  if (frontendStopped) {
    run("docker", ["start", "frontend"]);
  }
  await browser.close();
}
