import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, ApiError } from "../api/client";
import { ProductPlaceholder } from "../components/ProductPlaceholder";
import { QuantityStepper } from "../components/QuantityStepper";
import { ErrorState, LoadingState } from "../components/StateMessage";
import { useCart } from "../context/CartContext";
import { formatMoney } from "../lib/format";
import type { Product } from "../types";

export function ProductPage() {
  const { productCode = "" } = useParams();
  const { add } = useCart();

  const [product, setProduct] = useState<Product | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [quantity, setQuantity] = useState(1);
  const [added, setAdded] = useState(false);

  useEffect(() => {
    let active = true;
    setLoading(true);
    setError(null);
    setAdded(false);
    setQuantity(1);

    api
      .getProduct(productCode)
      .then(({ data }) => {
        if (active) setProduct(data);
      })
      .catch((err: unknown) => {
        if (!active) return;
        setProduct(null);
        setError(
          err instanceof ApiError && err.status === 404
            ? "Producto no encontrado."
            : err instanceof ApiError
              ? err.message
              : "No se pudo cargar el producto.",
        );
      })
      .finally(() => {
        if (active) setLoading(false);
      });

    return () => {
      active = false;
    };
  }, [productCode]);

  if (loading) return <LoadingState label="Cargando producto…" />;

  if (error || !product) {
    return (
      <div>
        <ErrorState message={error ?? "Producto no encontrado."} />
        <div className="mt-6 text-center">
          <Link to="/" className="text-sm font-medium text-emerald-700 hover:underline">
            Volver al catálogo
          </Link>
        </div>
      </div>
    );
  }

  const soldOut = product.stock <= 0;

  return (
    <div>
      <nav aria-label="Ruta de navegación">
        <ol className="flex items-center gap-1 text-xs text-gray-500">
          <li>
            <Link to="/" className="hover:text-gray-800">
              Catálogo
            </Link>
          </li>
          <li aria-hidden="true">/</li>
          <li aria-current="page" className="text-gray-800">
            {product.name}
          </li>
        </ol>
      </nav>

      <div className="mt-6 grid gap-8 lg:grid-cols-2 lg:items-start">
        <ProductPlaceholder
          name={product.name}
          productCode={product.productCode}
          className="aspect-square w-full rounded-xl"
        />

        <div>
          <div className="flex flex-wrap items-center gap-2">
            <span className="font-mono text-xs tracking-widest text-gray-500">
              {product.productCode}
            </span>
            <span
              className={`rounded-full px-2.5 py-1 text-xs font-medium ring-1 ring-inset ${
                soldOut
                  ? "bg-rose-50 text-rose-700 ring-rose-600/20"
                  : "bg-emerald-50 text-emerald-700 ring-emerald-600/20"
              }`}
            >
              {soldOut ? "Agotado" : `En stock: ${product.stock}`}
            </span>
          </div>

          <h1 className="mt-2 text-3xl font-semibold text-gray-900">{product.name}</h1>
          <p className="mt-3 text-sm leading-relaxed text-gray-600">{product.description}</p>
          <p className="mt-6 text-2xl font-semibold text-gray-900">
            {formatMoney(product.unitPrice)}
          </p>

          <div className="mt-6 flex flex-wrap items-center gap-3">
            <QuantityStepper
              value={quantity}
              max={product.stock}
              onChange={setQuantity}
              label={product.name}
            />
            <button
              type="button"
              disabled={soldOut}
              onClick={() => {
                add(product, quantity);
                setAdded(true);
              }}
              className="rounded-md bg-emerald-700 px-5 py-2.5 text-sm font-medium text-white transition hover:bg-emerald-800 disabled:cursor-not-allowed disabled:bg-gray-300"
            >
              Agregar al carrito
            </button>
          </div>

          {added ? (
            <p className="mt-3 text-sm text-emerald-700" role="status">
              Agregado al carrito.{" "}
              <Link to="/carrito" className="font-medium underline">
                Ver carrito
              </Link>
            </p>
          ) : null}

          <div className="mt-8 rounded-lg bg-gray-50 p-4 text-xs text-gray-500">
            El precio y el stock se consultan en vivo desde{" "}
            <span className="font-mono">inventory-service</span>. Al crear el pedido, el
            inventario se reserva dentro de la Saga.
          </div>
        </div>
      </div>
    </div>
  );
}
