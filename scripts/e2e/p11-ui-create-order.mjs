import { chromium } from "playwright";
import {
  api,
  assert,
  evidence,
  FRONTEND_URL,
  getSaga,
  launchBrowser,
  screenshotPath,
} from "./lib.mjs";

const PRODUCT = process.env.P11_PRODUCT ?? "PROD-002";
const log = evidence("P11-ui-create-order.log");

const browser = await launchBrowser(chromium);
const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
const page = await context.newPage();

try {
  const before = await api(`/api/inventory/${PRODUCT}`);
  assert(before.status === 200, `inventario responde para ${PRODUCT}`);
  const stockBefore = before.body.stock;
  log.log(`stock inicial ${PRODUCT}=${stockBefore}`);

  // 1. Flujo completo por la interfaz web.
  await page.goto(`${FRONTEND_URL}/producto/${PRODUCT}`);
  await page.getByRole("button", { name: "Agregar al carrito" }).click();
  await page.goto(`${FRONTEND_URL}/carrito`);
  assert(
    (await page.locator("main").innerText()).includes("Monitor UltraWide"),
    "el carrito contiene el producto agregado",
  );

  await page.goto(`${FRONTEND_URL}/checkout`);
  await page.getByLabel("Nombre").fill("P11 UI");
  await page.getByLabel("Correo").fill("p11@example.invalid");
  await page.getByRole("button", { name: "Crear pedido" }).click();
  await page.getByText("¡Pedido creado!").waitFor({ timeout: 30000 });
  const successText = await page.locator("main").innerText();
  const orderNumber = successText.match(/ORD-[A-Z0-9]+/)?.[0];
  assert(Boolean(orderNumber), `la interfaz devolvió el pedido ${orderNumber}`);
  await page.screenshot({ path: screenshotPath("P11-ui-order-created.png"), fullPage: true });

  // 2. Efectos reales en los servicios.
  const orders = await api("/api/orders");
  const created = orders.body.find((order) => order.orderNumber === orderNumber);
  assert(Boolean(created), "el pedido existe en order-service");
  const saga = await getSaga(orderNumber);
  assert(
    saga.status === 200 && saga.body.status === "COMPLETED" && saga.body.terminal === true,
    `Saga COMPLETED terminal (${saga.body?.status})`,
  );
  const after = await api(`/api/inventory/${PRODUCT}`);
  assert(
    after.body.stock === stockBefore - 1,
    `stock descontado: ${stockBefore} → ${after.body.stock}`,
  );

  // 3. Historial en la interfaz.
  await page.goto(`${FRONTEND_URL}/pedidos`);
  await page.getByText(orderNumber).first().waitFor({ timeout: 15000 });
  assert(
    (await page.locator("main").innerText()).includes(orderNumber),
    "el pedido aparece en el historial de la interfaz",
  );
  await page.screenshot({ path: screenshotPath("P11-ui-orders-history.png"), fullPage: true });

  log.log(
    `P11 OK orderNumber=${orderNumber} saga=COMPLETED stock=${stockBefore}→${after.body.stock}`,
  );
} finally {
  await browser.close();
}
