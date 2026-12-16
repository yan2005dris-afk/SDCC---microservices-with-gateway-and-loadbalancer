import { Link } from "react-router-dom";
import { ProductPlaceholder } from "../components/ProductPlaceholder";
import { QuantityStepper } from "../components/QuantityStepper";
import { EmptyState } from "../components/StateMessage";
import { useCart } from "../context/CartContext";
import { formatMoney } from "../lib/format";

export function CartPage() {
  const { lines, total, updateQuantity, remove, clear } = useCart();

  if (lines.length === 0) {
    return (
      <div>
        <h1 className="text-2xl font-semibold text-gray-900">Carrito</h1>
        <div className="mt-6">
          <EmptyState
            title="Tu carrito está vacío"
            hint="Agrega productos desde el catálogo para crear un pedido."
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
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-semibold text-gray-900">Carrito</h1>
        <button
          type="button"
          onClick={clear}
          className="text-sm text-gray-500 underline-offset-2 hover:text-rose-700 hover:underline"
        >
          Vaciar carrito
        </button>
      </div>

      <div className="mt-6 grid gap-8 lg:grid-cols-3 lg:items-start">
        <ul className="space-y-4 lg:col-span-2">
          {lines.map((line) => (
            <li
              key={line.productCode}
              className="flex gap-4 rounded-xl border border-gray-200 bg-white p-4"
            >
              <ProductPlaceholder
                name={line.name}
                productCode={line.productCode}
                className="size-20 shrink-0 rounded-lg"
              />
              <div className="flex min-w-0 flex-1 flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
                <div className="min-w-0">
                  <Link
                    to={`/producto/${encodeURIComponent(line.productCode)}`}
                    className="truncate text-sm font-medium text-gray-900 hover:underline"
                  >
                    {line.name}
                  </Link>
                  <p className="font-mono text-[11px] text-gray-500">{line.productCode}</p>
                  <p className="mt-1 text-xs text-gray-500">
                    {formatMoney(line.unitPrice)} · stock {line.stock}
                  </p>
                </div>

                <div className="flex items-center gap-3">
                  <QuantityStepper
                    value={line.quantity}
                    max={line.stock}
                    onChange={(value) => updateQuantity(line.productCode, value)}
                    label={line.name}
                  />
                  <p className="w-24 text-right text-sm font-medium text-gray-900">
                    {formatMoney(line.unitPrice * line.quantity)}
                  </p>
                  <button
                    type="button"
                    aria-label={`Quitar ${line.name}`}
                    onClick={() => remove(line.productCode)}
                    className="rounded-md p-1.5 text-gray-400 transition hover:bg-rose-50 hover:text-rose-700"
                  >
                    <svg
                      aria-hidden="true"
                      xmlns="http://www.w3.org/2000/svg"
                      fill="none"
                      viewBox="0 0 24 24"
                      strokeWidth={1.5}
                      stroke="currentColor"
                      className="size-4"
                    >
                      <path
                        strokeLinecap="round"
                        strokeLinejoin="round"
                        d="M6 18 18 6M6 6l12 12"
                      />
                    </svg>
                  </button>
                </div>
              </div>
            </li>
          ))}
        </ul>

        <aside className="rounded-xl border border-gray-200 bg-white p-6">
          <h2 className="text-sm font-semibold text-gray-900">Resumen</h2>
          <dl className="mt-4 space-y-2 text-sm">
            <div className="flex justify-between text-gray-600">
              <dt>Artículos</dt>
              <dd>{lines.reduce((count, line) => count + line.quantity, 0)}</dd>
            </div>
            <div className="flex justify-between border-t border-gray-100 pt-3 font-medium text-gray-900">
              <dt>Total</dt>
              <dd>{formatMoney(total)}</dd>
            </div>
          </dl>
          <Link
            to="/checkout"
            className="mt-5 block rounded-md bg-emerald-700 px-4 py-2.5 text-center text-sm font-medium text-white transition hover:bg-emerald-800"
          >
            Proceder al checkout
          </Link>
          <Link
            to="/"
            className="mt-3 block text-center text-sm text-gray-500 hover:text-gray-800"
          >
            Seguir comprando
          </Link>
        </aside>
      </div>
    </div>
  );
}
