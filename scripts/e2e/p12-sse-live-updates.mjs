import { assert, createOrder, evidence, openSse, sleep, waitFor } from "./lib.mjs";

const log = evidence("P12-sse-live-updates.log");
const events = [];
let resolveTerminal;
const terminal = new Promise((resolve) => {
  resolveTerminal = resolve;
});

const stream = openSse("/api/orders/monitoring/stream", {
  onOpen: () => log.log("conexión SSE abierta"),
  onEvent: (event) => {
    events.push(event);
    if (event.event === "snapshot") {
      log.log(`snapshot inicial: ${event.raw}`);
    } else if (event.event === "saga-transition") {
      log.log(
        `SSE id=${event.id} ${event.data.orderNumber} ${event.data.status} (${event.data.currentStep})`,
      );
      if (event.data.terminal) resolveTerminal(event.data);
    }
  },
});

try {
  await waitFor(() => events.some((event) => event.event === "snapshot"), {
    label: "snapshot inicial por SSE",
    timeoutMs: 20000,
  });

  const response = await createOrder(
    {
      customerName: "P12 SSE",
      customerEmail: "p12@example.invalid",
      productCode: "PROD-004",
      quantity: 1,
    },
    `p12-${Date.now()}`,
  );
  assert(response.status === 201, `pedido creado por el gateway (HTTP ${response.status})`);
  const orderNumber = response.body.orderNumber;
  log.log(
    `POST orderNumber=${orderNumber} instancia=${response.headers.get("x-instance-id")} (el stream puede vivir en otra instancia)`,
  );

  const final = await Promise.race([terminal, sleep(30000).then(() => null)]);
  assert(final !== null, "llegó una transición terminal por SSE sin recargar la página");

  const orderEvents = events.filter(
    (event) => event.event === "saga-transition" && event.data.orderNumber === orderNumber,
  );
  const statuses = orderEvents.map((event) => event.data.status);
  log.log(`estados recibidos: ${statuses.join(" → ")}`);
  assert(statuses.includes("STARTED"), "se observó STARTED por SSE");
  assert(statuses.includes("COMPLETED"), "se observó COMPLETED por SSE");
  assert(statuses.at(-1) === "COMPLETED", "la última transición del pedido es terminal");
  log.log("P12 OK: transiciones empujadas por SSE, sin polling desde el cliente");
} finally {
  stream.close();
}
