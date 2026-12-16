import { useCallback, useEffect, useMemo, useState } from "react";
import { api, ApiError } from "../api/client";
import { Pagination } from "../components/Pagination";
import { ProductCard } from "../components/ProductCard";
import { EmptyState, ErrorState, SkeletonGrid } from "../components/StateMessage";
import type { Product } from "../types";

// El backend limita size a 100: traemos todo y filtramos/paginamos en el cliente.
const FETCH_SIZE = 100;
const PAGE_SIZE = 9;

const SORT_OPTIONS = [
  { value: "name,asc", label: "Nombre A-Z" },
  { value: "name,desc", label: "Nombre Z-A" },
  { value: "unitPrice,asc", label: "Precio: menor a mayor" },
  { value: "unitPrice,desc", label: "Precio: mayor a menor" },
  { value: "stock,desc", label: "Más stock" },
];

export function CatalogPage() {
  const [products, setProducts] = useState<Product[]>([]);
  const [sort, setSort] = useState(SORT_OPTIONS[0].value);
  const [search, setSearch] = useState("");
  const [onlyAvailable, setOnlyAvailable] = useState(false);
  const [minPrice, setMinPrice] = useState("");
  const [maxPrice, setMaxPrice] = useState("");
  const [page, setPage] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data } = await api.listInventory(0, FETCH_SIZE, sort);
      setProducts(data.content);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "No se pudo cargar el catálogo.");
    } finally {
      setLoading(false);
    }
  }, [sort]);

  useEffect(() => {
    void load();
  }, [load]);

  useEffect(() => {
    setPage(0);
  }, [search, onlyAvailable, minPrice, maxPrice, sort]);

  const filtered = useMemo(() => {
    const term = search.trim().toLowerCase();
    const min = minPrice === "" ? null : Number(minPrice);
    const max = maxPrice === "" ? null : Number(maxPrice);

    return products.filter((product) => {
      if (
        term &&
        !`${product.name} ${product.productCode} ${product.description}`
          .toLowerCase()
          .includes(term)
      ) {
        return false;
      }
      if (onlyAvailable && product.stock <= 0) return false;
      if (min !== null && Number.isFinite(min) && product.unitPrice < min) return false;
      if (max !== null && Number.isFinite(max) && product.unitPrice > max) return false;
      return true;
    });
  }, [products, search, onlyAvailable, minPrice, maxPrice]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const safePage = Math.min(page, totalPages - 1);
  const visible = filtered.slice(safePage * PAGE_SIZE, (safePage + 1) * PAGE_SIZE);

  return (
    <div>
      <div className="max-w-lg">
        <h1 className="text-2xl font-semibold text-gray-900 sm:text-3xl">Catálogo</h1>
        <p className="mt-2 text-sm text-gray-600">
          Productos y stock reales de <span className="font-mono text-xs">inventory-service</span>{" "}
          a través del gateway.
        </p>
      </div>

      <div className="mt-6 lg:grid lg:grid-cols-4 lg:items-start lg:gap-8">
        <aside className="hidden space-y-6 rounded-xl border border-gray-200 bg-white p-5 lg:block">
          <div>
            <label htmlFor="search" className="block text-xs font-medium text-gray-700">
              Buscar
            </label>
            <input
              id="search"
              type="search"
              value={search}
              onChange={(event) => setSearch(event.target.value)}
              placeholder="Nombre, código o descripción"
              className="mt-1 w-full rounded-md border border-gray-300 px-3 py-2 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
            />
          </div>

          <div>
            <label htmlFor="sort" className="block text-xs font-medium text-gray-700">
              Ordenar por
            </label>
            <select
              id="sort"
              value={sort}
              onChange={(event) => setSort(event.target.value)}
              className="mt-1 w-full rounded-md border border-gray-300 bg-white px-3 py-2 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
            >
              {SORT_OPTIONS.map((option) => (
                <option key={option.value} value={option.value}>
                  {option.label}
                </option>
              ))}
            </select>
          </div>

          <fieldset className="border-t border-gray-200 pt-6">
            <legend className="text-xs font-medium text-gray-700">Disponibilidad</legend>
            <label className="mt-3 flex items-center gap-2">
              <input
                type="checkbox"
                checked={onlyAvailable}
                onChange={(event) => setOnlyAvailable(event.target.checked)}
                className="size-4 rounded border-gray-300 accent-emerald-700"
              />
              <span className="text-sm text-gray-700">Solo con stock</span>
            </label>
          </fieldset>

          <fieldset className="border-t border-gray-200 pt-6">
            <legend className="text-xs font-medium text-gray-700">Precio</legend>
            <div className="mt-3 flex items-center gap-2">
              <label className="flex flex-1 items-center gap-1">
                <span className="text-sm text-gray-500">$</span>
                <input
                  type="number"
                  min={0}
                  placeholder="Mín"
                  value={minPrice}
                  onChange={(event) => setMinPrice(event.target.value)}
                  className="w-full rounded-md border border-gray-300 px-2 py-1.5 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
                />
              </label>
              <span className="text-gray-400">–</span>
              <label className="flex flex-1 items-center gap-1">
                <span className="text-sm text-gray-500">$</span>
                <input
                  type="number"
                  min={0}
                  placeholder="Máx"
                  value={maxPrice}
                  onChange={(event) => setMaxPrice(event.target.value)}
                  className="w-full rounded-md border border-gray-300 px-2 py-1.5 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
                />
              </label>
            </div>
          </fieldset>
        </aside>

        <div className="mt-6 lg:col-span-3 lg:mt-0">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p className="text-sm text-gray-500">
              {loading ? "Cargando productos…" : `${filtered.length} resultados`}
            </p>
            <div className="flex gap-2 lg:hidden">
              <input
                type="search"
                value={search}
                onChange={(event) => setSearch(event.target.value)}
                placeholder="Buscar…"
                aria-label="Buscar productos"
                className="w-40 rounded-md border border-gray-300 px-3 py-1.5 text-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
              />
              <select
                value={sort}
                onChange={(event) => setSort(event.target.value)}
                aria-label="Ordenar productos"
                className="rounded-md border border-gray-300 bg-white px-2 py-1.5 text-sm"
              >
                {SORT_OPTIONS.map((option) => (
                  <option key={option.value} value={option.value}>
                    {option.label}
                  </option>
                ))}
              </select>
            </div>
          </div>

          {loading ? (
            <div className="mt-6">
              <SkeletonGrid />
            </div>
          ) : error ? (
            <div className="mt-6">
              <ErrorState message={error} onRetry={() => void load()} />
            </div>
          ) : visible.length === 0 ? (
            <div className="mt-6">
              <EmptyState
                title="Sin productos"
                hint="Ajusta los filtros o verifica que inventory-service tenga datos."
              />
            </div>
          ) : (
            <>
              <ul className="mt-6 grid grid-cols-2 gap-x-4 gap-y-8 sm:grid-cols-3">
                {visible.map((product) => (
                  <li key={product.productCode}>
                    <ProductCard product={product} />
                  </li>
                ))}
              </ul>
              <Pagination page={safePage} totalPages={totalPages} onChange={setPage} />
            </>
          )}
        </div>
      </div>
    </div>
  );
}
