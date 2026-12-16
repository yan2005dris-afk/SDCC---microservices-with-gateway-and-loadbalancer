import { api, assert, createOrder, evidence, getSaga, sql } from "./lib.mjs";

const PRODUCT = process.env.P13_PRODUCT ?? "PROD-003";
const log = evidence("P13-concurrency-stock.log");

const before = await api(`/api/inventory/${PRODUCT}`);
assert(before.status === 200, `inventario responde para ${PRODUCT}`);
const stockBefore = before.body.stock;
const reservedBefore = before.body.reservedStock ?? 0;
log.log(`estado inicial ${PRODUCT}: stock=${stockBefore} reserved=${reservedBefore}`);

// Setup experimental: deja exactamente 2 unidades disponibles para forzar contención.
sql(
  "inventory_db",
  `UPDATE inventory_products SET stock = 2, reserved_stock = 0 WHERE product_code = '${PRODUCT}';`,
);
log.log("setup SQL: stock=2, reserved_stock=0 (recurso limitado)");

const movementIdBefore = sql(
  "inventory_db",
  "SELECT coalesce(max(id), 0) FROM stock_movement_history;",
);

try {
  const key = `p13-${Date.now()}`;
  const responses = await Promise.all(
    [1, 2, 3].map((n) =>
      createOrder(
        {
          customerName: `P13 concurrente ${n}`,
          customerEmail: `p13-${n}@example.invalid`,
          productCode: PRODUCT,
          quantity: 2,
        },
        `${key}-${n}`,
      ),
    ),
  );
  log.log(`resultados HTTP: ${responses.map((response) => response.status).join(", ")}`);

  const created = responses.filter((response) => response.status === 201);
  const rejected = responses.filter((response) => response.status >= 400);
  assert(created.length === 1, "exactamente un pedido se creó");
  assert(rejected.length === 2, "los otros dos se rechazaron");
  assert(
    rejected.every((response) => response.status === 400),
    "los rechazos son 400 por stock insuficiente",
  );

  const after = await api(`/api/inventory/${PRODUCT}`);
  assert(after.body.stock === 0, `stock final 0 (${after.body.stock})`);
  assert(
    (after.body.reservedStock ?? 0) === 2,
    `reservedStock final 2 (${after.body.reservedStock})`,
  );

  const winner = created[0].body.orderNumber;
  const movements = sql(
    "inventory_db",
    `SELECT movement_type || ':' || count(*) FROM stock_movement_history
     WHERE id > ${movementIdBefore} GROUP BY movement_type ORDER BY movement_type;`,
  );
  log.log(`movimientos nuevos: ${movements.replace(/\n/g, ", ") || "ninguno"}`);
  assert(/RESERVATION:1/.test(movements), "una sola reserva registrada (sin duplicados)");
  assert(!/RELEASE/.test(movements), "no hubo liberaciones: no se reservó de más");

  const saga = await getSaga(winner);
  assert(
    saga.body.status === "COMPLETED",
    `la Saga ganadora terminó COMPLETED (${saga.body.status})`,
  );

  const negative = sql(
    "inventory_db",
    "SELECT count(*) FROM inventory_products WHERE stock < 0 OR reserved_stock < 0;",
  );
  assert(negative === "0", "ningún stock negativo en la base");

  log.log(`P13 OK: 3 solicitudes concurrentes, 1 ganadora (${winner}), sin sobreventa`);
} finally {
  // Restaura el estado previo del entorno experimental.
  sql(
    "inventory_db",
    `UPDATE inventory_products SET stock = ${stockBefore}, reserved_stock = ${reservedBefore} WHERE product_code = '${PRODUCT}';`,
  );
  log.log("estado de inventario restaurado al inicial");
}
