import { useRef, useState, type FormEvent } from "react";
import { Link } from "react-router-dom";
import { api, ApiError } from "../api/client";
import { EmptyState } from "../components/StateMessage";
import { useCart, type CartLine } from "../context/CartContext";
import { formatMoney, newIdempotencyKey } from "../lib/format";
import type { Order } from "../types";

type LineResult = {
  line: CartLine;
  ok: boolean;
  order?: Order;
  replayed?: boolean;
  error?: string;
};

export function CheckoutPage() {
  const { lines, total, clear, remove } = useCart();
  const [customerName, setCustomerName] = useState("");
  const [customerEmail, setCustomerEmail] = useState("");
  const [processing, setProcessing] = useState(false);
  const [results, setResults] = useState<LineResult[] | null>(null);

  // Claves de idempotencia por línea: se reutilizan si se reintenta el mismo envío.
  const keys = useRef<Record<string, string>>({});

  const allSucceeded = results !== null && results.every((result) => result.ok);

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();
    if (processing || lines.length === 0) return;

    setProcessing(true);
    setResults(null);

    const collected: LineResult[] = [];
    for (const line of lines) {
      const cartKey = `${line.productCode}:${line.quantity}`;
      const idempotencyKey = keys.current[cartKey] ?? newIdempotencyKey();
      keys.current[cartKey] = idempotencyKey;

      try {
        const { data, status } = await api.createOrder(
          {
            customerName: customerName.trim() || undefined,
            customerEmail: customerEmail.trim() || undefined,
            productCode: line.productCode,
            quantity: line.quantity,
          },
          idempotencyKey,
        );
        delete keys.current[cartKey];
        collected.push({ line, ok: true, order: data, replayed: status === 200 });
      } catch (err) {
        collected.push({
          line,
          ok: false,
          error: err instanceof ApiError ? err.message : "Error inesperado al crear el pedido.",
        });
      }
    }

    setResults(collected);
    setProcessing(false);

    if (collected.every((result) => result.ok)) {
      clear();
    } else {
      // Lo que ya se creó no debe volver a enviarse en el reintento.
      collected
        .filter((result) => result.ok)
        .forEach((result) => remove(result.line.productCode));
    }
  }

  if (results !== null && allSucceeded) {
    return (
      <div className="mx-auto max-w-xl text-center">
        <div className="rounded-xl border border-emerald-200 bg-emerald-50 p-8">
          <p className="text-lg font-semibold text-emerald-800">¡Pedido creado!</p>
          <p className="mt-1 text-sm text-emerald-700">
            La Saga se ejecutó en order-service; puedes seguir su estado en el historial.
          </p>
          <ul className="mt-5 space-y-2 text-left">
            {results.map((result) => (
              <li
                key={result.line.productCode}
                className="flex items-center justify-between gap-3 rounded-lg bg-white/70 px-4 py-3 text-sm"
              >
                <span className="font-mono text-xs text-gray-700">
                  {result.order?.orderNumber}
                </span>
                <span className="text-gray-600">{result.line.name}</span>
                <Link
                  to={`/pedidos/${result.order?.id}`}
                  className="font-medium text-emerald-700 hover:underline"
                >
                  Ver estado
                </Link>
              </li>
            ))}
          </ul>
          <div className="mt-6 flex justify-center gap-3">
            <Link
              to="/pedidos"
              className="rounded-md bg-emerald-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-emerald-800"
            >
              Ir a mis pedidos
            </Link>
            <Link
              to="/"
              className="rounded-md border border-emerald-700 px-4 py-2 text-sm font-medium text-emerald-700 transition hover:bg-emerald-50"
            >
              Seguir comprando
            </Link>
          </div>
        </div>
      </div>
    );
  }

  if (lines.length === 0) {
    return (
      <div>
        <h1 className="text-2xl font-semibold text-gray-900">Checkout</h1>
        <div className="mt-6">
          <EmptyState
            title="No hay nada que pagar"
            hint="Agrega productos al carrito antes de crear un pedido."
            action={
              <Link
                to="/"
                className="rounded-md bg-emerald-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-emerald-800"
              >
                Ir al catálogo
              </Link>
            }
          />
        </div>
      </div>
    );
  }

  return (
    <div>
      <h1 className="text-2xl font-semibold text-gray-900">Checkout</h1>
      <p className="mt-2 max-w-2xl text-sm text-gray-600">
        Cada línea del carrito crea un pedido en <span className="font-mono text-xs">order-service</span>{" "}
        con su propia clave de idempotencia (un doble clic no duplica pedidos).
      </p>

      <div className="mt-6 grid gap-8 lg:grid-cols-3 lg:items-start">
        <form onSubmit={handleSubmit} className="space-y-5 lg:col-span-2">
          <fieldset className="rounded-xl border border-gray-200 bg-white p-6">
            <legend className="px-1 text-sm font-semibold text-gray-900">Datos del cliente</legend>
            <div className="mt-4 grid gap-4 sm:grid-cols-2">
              <div>
                <label htmlFor="customerName" className="block text-xs font-medium text-gray-700">
                  Nombre
                </label>
                <input
                  id="customerName"
                  value={customerName}
                  onChange={(event) => setCustomerName(event.target.value)}
                  placeholder="Cliente General"
                  className="mt-1 w-full rounded-md border border-gray-300 px-3 py-2 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
                />
              </div>
              <div>
                <label htmlFor="customerEmail" className="block text-xs font-medium text-gray-700">
                  Correo
                </label>
                <input
                  id="customerEmail"
                  type="email"
                  value={customerEmail}
                  onChange={(event) => setCustomerEmail(event.target.value)}
                  placeholder="cliente@distribuidos.com"
                  className="mt-1 w-full rounded-md border border-gray-300 px-3 py-2 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
                />
              </div>
            </div>
            <p className="mt-3 text-xs text-gray-500">
              Ambos son opcionales: el backend aplica valores por defecto si se dejan vacíos.
            </p>
          </fieldset>

          <fieldset className="rounded-xl border border-gray-200 bg-white p-6">
            <legend className="px-1 text-sm font-semibold text-gray-900">Tu pedido</legend>
            <ul className="mt-4 divide-y divide-gray-100">
              {lines.map((line) => (
                <li key={line.productCode} className="flex items-center justify-between gap-3 py-3 text-sm">
                  <div className="min-w-0">
                    <p className="truncate font-medium text-gray-900">{line.name}</p>
                    <p className="font-mono text-[11px] text-gray-500">
                      {line.productCode} × {line.quantity}
                    </p>
                  </div>
                  <p className="font-medium text-gray-900">
                    {formatMoney(line.unitPrice * line.quantity)}
                  </p>
                </li>
              ))}
            </ul>
          </fieldset>

          {results && !allSucceeded ? (
            <div role="alert" className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm">
              <p className="font-medium text-amber-800">Algunas líneas no se pudieron crear</p>
              <ul className="mt-2 space-y-1 text-amber-700">
                {results
                  .filter((result) => !result.ok)
                  .map((result) => (
                    <li key={result.line.productCode}>
                      {result.line.name}: {result.error}
                    </li>
                  ))}
              </ul>
            </div>
          ) : null}

          <button
            type="submit"
            disabled={processing}
            className="w-full rounded-md bg-emerald-700 px-4 py-3 text-sm font-medium text-white transition hover:bg-emerald-800 disabled:cursor-wait disabled:opacity-60 sm:w-auto"
          >
            {processing ? "Creando pedido…" : "Crear pedido"}
          </button>
        </form>

        <aside className="rounded-xl border border-gray-200 bg-white p-6">
          <h2 className="text-sm font-semibold text-gray-900">Resumen</h2>
          <dl className="mt-4 space-y-2 text-sm">
            <div className="flex justify-between text-gray-600">
              <dt>Artículos</dt>
              <dd>{lines.reduce((count, line) => count + line.quantity, 0)}</dd>
            </div>
            <div className="flex justify-between text-gray-600">
              <dt>Pedidos a crear</dt>
              <dd>{lines.length}</dd>
            </div>
            <div className="flex justify-between border-t border-gray-100 pt-3 font-medium text-gray-900">
              <dt>Total</dt>
              <dd>{formatMoney(total)}</dd>
            </div>
          </dl>
          <Link to="/carrito" className="mt-4 block text-center text-sm text-gray-500 hover:text-gray-800">
            Volver al carrito
          </Link>
        </aside>
      </div>
    </div>
  );
}
