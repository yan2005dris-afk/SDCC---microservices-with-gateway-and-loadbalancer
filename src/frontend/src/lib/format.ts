const moneyFormatter = new Intl.NumberFormat("es-MX", {
  style: "currency",
  currency: "USD",
});

/** Formatea un monto (Jackson puede serializar BigDecimal como número o texto). */
export function formatMoney(value: number | string | null | undefined): string {
  const amount = typeof value === "string" ? Number(value) : (value ?? 0);
  return moneyFormatter.format(Number.isFinite(amount) ? amount : 0);
}

/** Formatea una fecha ISO del backend para mostrarla en pantalla. */
export function formatDateTime(value: string | null | undefined): string {
  if (!value) return "—";
  const date = new Date(value);
  return Number.isNaN(date.getTime())
    ? value
    : date.toLocaleString("es-MX", { dateStyle: "medium", timeStyle: "short" });
}

/**
 * Clave de idempotencia para el checkout.
 * `crypto.randomUUID` solo existe en contextos seguros (https o localhost);
 * en http por IP de red local se usa un fallback.
 */
export function newIdempotencyKey(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }
  return `key-${Date.now()}-${Math.random().toString(16).slice(2, 10)}`;
}
