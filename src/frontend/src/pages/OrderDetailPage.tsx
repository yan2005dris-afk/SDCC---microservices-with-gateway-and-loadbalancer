import { useCallback, useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, ApiError } from "../api/client";
import { MetaChips } from "../components/MetaChips";
import { OrderStatusBadge } from "../components/OrderStatusBadge";
import { SagaTimeline } from "../components/SagaTimeline";
import { ErrorState, LoadingState } from "../components/StateMessage";
import { formatDateTime, formatMoney } from "../lib/format";
import type { Order, ResponseMeta, Saga } from "../types";

const POLL_INTERVAL_MS = 3000;

export function OrderDetailPage() {
  const { id = "" } = useParams();
  const orderId = Number(id);

  const [order, setOrder] = useState<Order | null>(null);
  const [meta, setMeta] = useState<ResponseMeta | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [critical, setCritical] = useState(false);

  const [saga, setSaga] = useState<Saga | null>(null);
  const [sagaError, setSagaError] = useState<string | null>(null);
  const [sagaLoading, setSagaLoading] = useState(false);
  const [manualRefresh, setManualRefresh] = useState(0);

  const loadOrder = useCallback(async () => {
    if (!Number.isFinite(orderId)) {
      setError("Identificador de pedido inválido.");
      setLoading(false);
      return;
    }
    setLoading(true);
    setError(null);
    try {
      const { data, meta } = await api.getOrder(orderId, critical);
      setOrder(data);
      setMeta(meta);
    } catch (err) {
      setOrder(null);
      setError(err instanceof ApiError ? err.message : "No se pudo cargar el pedido.");
    } finally {
      setLoading(false);
    }
  }, [orderId, critical]);

  useEffect(() => {
    void loadOrder();
  }, [loadOrder]);

  const loadSaga = useCallback(async (): Promise<Saga | null> => {
    if (!order) return null;
    setSagaLoading(true);
    try {
      const { data } = await api.getSaga(order.orderNumber);
      setSaga(data);
      setSagaError(null);
      return data;
    } catch (err) {
      setSaga(null);
      setSagaError(
        err instanceof ApiError && err.status === 404
          ? "Sin saga registrada para este pedido."
          : err instanceof ApiError
            ? err.message
            : "No se pudo consultar la saga.",
      );
      return null;
    } finally {
      setSagaLoading(false);
    }
  }, [order]);

  // Polling de la saga mientras no sea terminal (y refresco manual).
  useEffect(() => {
    if (!order) return;
    let active = true;
    let timer: number | undefined;

    const tick = async () => {
      const current = await loadSaga();
      if (active && current && !current.terminal) {
        timer = window.setTimeout(() => void tick(), POLL_INTERVAL_MS);
      }
    };

    void tick();
    return () => {
      active = false;
      if (timer !== undefined) window.clearTimeout(timer);
    };
  }, [order, loadSaga, manualRefresh]);

  if (loading) return <LoadingState label="Cargando pedido…" />;
  if (error || !order) {
    return (
      <div>
        <ErrorState message={error ?? "Pedido no encontrado."} onRetry={() => void loadOrder()} />
        <div className="mt-6 text-center">
          <Link to="/pedidos" className="text-sm font-medium text-emerald-700 hover:underline">
            Volver al historial
          </Link>
        </div>
      </div>
    );
  }

  return (
    <div>
      <nav aria-label="Ruta de navegación">
        <ol className="flex items-center gap-1 text-xs text-gray-500">
          <li>
            <Link to="/pedidos" className="hover:text-gray-800">
              Pedidos
            </Link>
          </li>
          <li aria-hidden="true">/</li>
          <li aria-current="page" className="font-mono text-gray-800">
            {order.orderNumber}
          </li>
        </ol>
      </nav>

      <div className="mt-4 flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-3">
          <h1 className="font-mono text-xl font-semibold text-gray-900">{order.orderNumber}</h1>
          <OrderStatusBadge status={order.status} />
        </div>
        <p className="text-xs text-gray-500">Creado: {formatDateTime(order.createdAt)}</p>
      </div>

      <div className="mt-8 grid gap-8 lg:grid-cols-2 lg:items-start">
        <section className="rounded-xl border border-gray-200 bg-white p-6">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <h2 className="text-sm font-semibold text-gray-900">Detalle del pedido</h2>
            <label className="flex items-center gap-2 text-xs text-gray-600">
              <input
                type="checkbox"
                checked={critical}
                onChange={(event) => setCritical(event.target.checked)}
                className="size-3.5 rounded border-gray-300 accent-emerald-700"
              />
              Lectura crítica (primario)
            </label>
          </div>

          {meta ? (
            <div className="mt-3">
              <MetaChips meta={meta} />
            </div>
          ) : null}

          <dl className="mt-4 grid gap-x-6 gap-y-2 text-sm sm:grid-cols-2">
            <div>
              <dt className="text-xs text-gray-500">Cliente</dt>
              <dd className="text-gray-900">{order.customerName}</dd>
            </div>
            <div>
              <dt className="text-xs text-gray-500">Correo</dt>
              <dd className="truncate text-gray-900">{order.customerEmail}</dd>
            </div>
          </dl>

          <ul className="mt-5 divide-y divide-gray-100 border-t border-gray-100">
            {order.items.map((item) => (
              <li key={item.id} className="flex items-center justify-between gap-3 py-3 text-sm">
                <div className="min-w-0">
                  <p className="truncate font-medium text-gray-900">{item.productName}</p>
                  <p className="font-mono text-[11px] text-gray-500">
                    {item.productCode} × {item.quantity} · {formatMoney(item.unitPrice)}
                  </p>
                </div>
                <p className="font-medium text-gray-900">{formatMoney(item.subtotal)}</p>
              </li>
            ))}
          </ul>

          <div className="mt-3 flex justify-between border-t border-gray-200 pt-3 text-sm font-semibold text-gray-900">
            <span>Total</span>
            <span>{formatMoney(order.totalAmount)}</span>
          </div>
        </section>

        <section>
          <div className="mb-3 flex items-center justify-between">
            <h2 className="text-sm font-semibold text-gray-900">Estado de la Saga</h2>
            <button
              type="button"
              disabled={sagaLoading}
              onClick={() => setManualRefresh((value) => value + 1)}
              className="rounded-md border border-gray-300 px-3 py-1.5 text-xs text-gray-700 transition hover:bg-gray-50 disabled:opacity-50"
            >
              {sagaLoading ? "Actualizando…" : "Actualizar ahora"}
            </button>
          </div>

          {saga ? (
            <SagaTimeline saga={saga} />
          ) : (
            <div className="rounded-xl border border-dashed border-gray-300 bg-white px-6 py-10 text-center text-sm text-gray-500">
              {sagaError ?? "Consultando la saga…"}
            </div>
          )}
        </section>
      </div>
    </div>
  );
}
