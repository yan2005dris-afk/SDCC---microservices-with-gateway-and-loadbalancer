import { Link } from "react-router-dom";
import { useCart } from "../context/CartContext";
import { formatMoney } from "../lib/format";
import type { Product } from "../types";
import { ProductPlaceholder } from "./ProductPlaceholder";

export function ProductCard({ product }: { product: Product }) {
  const { add } = useCart();
  const soldOut = product.stock <= 0;

  return (
    <article className="group relative flex flex-col">
      <div className="relative overflow-hidden rounded-lg">
        {soldOut ? (
          <p className="absolute start-2 top-2 z-10 rounded-full bg-white px-2 py-1 text-xs font-medium text-gray-900">
            Agotado
          </p>
        ) : product.stock <= 5 ? (
          <p className="absolute start-2 top-2 z-10 rounded-full bg-amber-400 px-2 py-1 text-xs font-medium text-gray-900">
            Quedan {product.stock}
          </p>
        ) : null}
        <Link
          to={`/producto/${encodeURIComponent(product.productCode)}`}
          className="block focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-emerald-700"
        >
          <ProductPlaceholder
            name={product.name}
            productCode={product.productCode}
            className="aspect-square w-full transition duration-500 group-hover:scale-105"
          />
        </Link>
      </div>

      <h3 className="mt-3 text-sm font-medium text-gray-900">
        <Link
          to={`/producto/${encodeURIComponent(product.productCode)}`}
          className="hover:underline"
        >
          {product.name}
        </Link>
      </h3>
      <p className="mt-1 line-clamp-1 text-xs text-gray-600">{product.description}</p>

      <div className="mt-2 flex items-center justify-between gap-2">
        <p className="text-sm font-medium text-gray-900">{formatMoney(product.unitPrice)}</p>
        <button
          type="button"
          disabled={soldOut}
          onClick={() => add(product, 1)}
          className="rounded-md border border-emerald-700 px-2.5 py-1 text-xs font-medium text-emerald-700 transition hover:bg-emerald-50 disabled:cursor-not-allowed disabled:border-gray-300 disabled:text-gray-400"
        >
          + Agregar
        </button>
      </div>
    </article>
  );
}
