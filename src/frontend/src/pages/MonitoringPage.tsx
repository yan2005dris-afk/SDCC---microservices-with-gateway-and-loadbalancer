import { useCallback, useEffect, useState } from "react";
import { api, ApiError } from "../api/client";
import { ErrorState, LoadingState } from "../components/StateMessage";
import { formatDateTime } from "../lib/format";
import { useEventStream, type StreamStatus } from "../lib/useEventStream";
import type { CorrelationHistory, MonitoringSnapshot, SagaTransitionEvent } from "../types";

const STATUS_STYLES: Record<string, string> = {
  UP: "bg-emerald-50 text-emerald-700 ring-emerald-600/20",
  DOWN: "bg-rose-50 text-rose-700 ring-rose-600/20",
  UNKNOWN: "bg-amber-50 text-amber-700 ring-amber-600/20",
};

const CONNECTION: Record<StreamStatus, { label: string; className: string }> = {
  connecting: { label: "Conectando…", className: "bg-gray-100 text-gray-600" },
  open: { label: "En vivo · SSE", className: "bg-emerald-50 text-emerald-700" },
  reconnecting: { label: "Reconectando…", className: "bg-amber-50 text-amber-700" },
  closed: { label: "Sin conexión", className: "bg-gray-100 text-gray-500" },
};

function StatusPill({ status }: { status: string }) {
  const style = STATUS_STYLES[status] ?? STATUS_STYLES.UNKNOWN;
  return (
    <span
      className={`inline-flex items-center rounded-full px-2 py-0.5 text-[11px] font-medium ring-1 ring-inset ${style}`}
    >
      {status}
    </span>
  );
}

function SagaStatusPill({ status }: { status: string }) {
  let style = "bg-sky-50 text-sky-700 ring-sky-600/20";
  if (status === "COMPLETED") style = "bg-emerald-50 text-emerald-700 ring-emerald-600/20";
  else if (status === "FAILED") style = "bg-rose-50 text-rose-700 ring-rose-600/20";
  else if (status.startsWith("COMPENSAT")) style = "bg-amber-50 text-amber-700 ring-amber-600/20";
  return (
    <span
      className={`inline-flex items-center rounded-full px-2 py-0.5 font-mono text-[11px] font-medium ring-1 ring-inset ${style}`}
    >
      {status}
    </span>
  );
}

function CountCard({ title, counts }: { title: string; counts: Record<string, number> }) {
  const entries = Object.entries(counts);
  return (
    <section className="rounded-xl border border-gray-200 bg-white p-5">
      <h2 className="text-sm font-semibold text-gray-900">{title}</h2>
      {entries.length === 0 ? (
        <p className="mt-2 text-sm text-gray-500">Sin datos todavía.</p>
      ) : (
        <ul className="mt-3 flex flex-wrap gap-2">
          {entries.map(([status, total]) => (
            <li
              key={status}
              className="rounded-lg bg-gray-50 px-3 py-1.5 text-xs text-gray-700 ring-1 ring-inset ring-gray-200"
            >
              <span className="font-mono">{status}</span>{" "}
              <span className="font-semibold text-gray-900">{total}</span>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

export function MonitoringPage() {
  const [snapshot, setSnapshot] = useState<MonitoringSnapshot | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [events, setEvents] = useState<SagaTransitionEvent[]>([]);
  const [correlationId, setCorrelationId] = useState("");
  const [history, setHistory] = useState<CorrelationHistory | null>(null);
  const [historyLoading, setHistoryLoading] = useState(false);
  const [historyError, setHistoryError] = useState<string | null>(null);

  const loadSnapshot = useCallback(async () => {
    try {
      const { data } = await api.getMonitoringSnapshot();
      setSnapshot(data);
      setError(null);
    } catch (err) {
      setError(err instanceof ApiError ? err.message : "No se pudo cargar el monitoreo.");
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadSnapshot();
    // Las colas y la disponibilidad son estado externo: se refresca el snapshot
    // cada 10 s; las transiciones llegan en vivo por SSE.
    const timer = window.setInterval(() => void loadSnapshot(), 10000);
    return () => window.clearInterval(timer);
  }, [loadSnapshot]);

  const streamStatus = useEventStream("/api/orders/monitoring/stream", {
    onOpen: () => void loadSnapshot(),
    events: {
      "saga-transition": (data) => {
        const event = data as SagaTransitionEvent;
        setEvents((current) =>
          [event, ...current.filter((item) => item.id !== event.id)].slice(0, 30),
        );
      },
    },
  });

  const search = useCallback(async (value: string) => {
    const cid = value.trim();
    if (!cid) return;
    setCorrelationId(cid);
    setHistoryLoading(true);
    setHistoryError(null);
    try {
      const { data } = await api.getCorrelationHistory(cid);
      setHistory(data);
    } catch (err) {
      setHistory(null);
      setHistoryError(
        err instanceof ApiError ? err.message : "No se pudo consultar la correlación.",
      );
    } finally {
      setHistoryLoading(false);
    }
  }, []);

  const connection = CONNECTION[streamStatus];

  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold text-gray-900">Panel de monitoreo</h1>
          <p className="mt-2 text-sm text-gray-600">
            Disponibilidad, procesos y colas reales del sistema distribuido.
          </p>
        </div>
        <div className="flex items-center gap-3">
          <span
            className={`inline-flex items-center gap-2 rounded-full px-3 py-1 text-xs font-medium ${connection.className}`}
          >
            <span
              aria-hidden="true"
              className={`size-2 rounded-full ${
                streamStatus === "open"
                  ? "bg-emerald-600"
                  : streamStatus === "reconnecting"
                    ? "animate-pulse bg-amber-500"
                    : "bg-gray-400"
              }`}
            />
            {connection.label}
          </span>
          <button
            type="button"
            onClick={() => void loadSnapshot()}
            className="rounded-md border border-gray-300 px-3 py-1.5 text-sm text-gray-700 transition hover:bg-gray-50"
          >
            Actualizar
          </button>
        </div>
      </div>

      {loading && !snapshot ? (
        <LoadingState label="Consultando servicios y colas…" />
      ) : error && !snapshot ? (
        <div className="mt-6">
          <ErrorState message={error} onRetry={() => void loadSnapshot()} />
        </div>
      ) : snapshot ? (
        <>
          <section className="mt-6">
            <div className="flex items-center justify-between">
              <h2 className="text-sm font-semibold text-gray-900">
                Disponibilidad de servicios
              </h2>
              <p className="text-xs text-gray-500">
                Consulta: {formatDateTime(snapshot.generatedAt)}
              </p>
            </div>
            <ul className="mt-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              {snapshot.services.map((service) => (
                <li
                  key={`${service.kind}-${service.name}-${service.instance}`}
                  className="rounded-xl border border-gray-200 bg-white p-4"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-[10px] font-semibold uppercase tracking-wider text-gray-400">
                      {service.kind}
                    </span>
                    <StatusPill status={service.status} />
                  </div>
                  <p className="mt-2 text-sm font-semibold text-gray-900">{service.name}</p>
                  <p
                    className="truncate font-mono text-[11px] text-gray-500"
                    title={service.instance}
                  >
                    {service.instance}
                  </p>
                  <p className="mt-1 text-xs text-gray-500">
                    {service.latencyMs !== null ? `${service.latencyMs} ms · ` : ""}
                    {service.detail ?? "sin detalle"}
                  </p>
                </li>
              ))}
            </ul>
          </section>

          <div className="mt-6 grid gap-4 lg:grid-cols-2">
            <CountCard title="Pedidos por estado" counts={snapshot.processes.orders} />
            <CountCard title="Sagas por estado" counts={snapshot.processes.sagas} />
          </div>

          <section className="mt-6 rounded-xl border border-gray-200 bg-white">
            <div className="flex flex-wrap items-center justify-between gap-3 border-b border-gray-100 px-5 py-4">
              <h2 className="text-sm font-semibold text-gray-900">Colas de RabbitMQ</h2>
              <div className="flex items-center gap-4 text-xs text-gray-600">
                <span>
                  Pendientes: <strong>{snapshot.queueTotals.pending}</strong>
                </span>
                <span className={snapshot.queueTotals.dlq > 0 ? "text-rose-700" : ""}>
                  DLQ: <strong>{snapshot.queueTotals.dlq}</strong>
                </span>
              </div>
            </div>
            {snapshot.queues.length === 0 ? (
              <p className="px-5 py-6 text-sm text-gray-500">
                No se pudieron leer las colas (¿RabbitMQ disponible?).
              </p>
            ) : (
              <div className="overflow-x-auto">
                <table className="min-w-full divide-y divide-gray-200 text-sm">
                  <thead className="bg-gray-50 text-left text-xs uppercase tracking-wide text-gray-500">
                    <tr>
                      <th scope="col" className="px-5 py-3 font-medium">Cola</th>
                      <th scope="col" className="px-5 py-3 font-medium">Mensajes</th>
                      <th scope="col" className="px-5 py-3 font-medium">Listos</th>
                      <th scope="col" className="px-5 py-3 font-medium">Sin ack</th>
                      <th scope="col" className="px-5 py-3 font-medium">Consumidores</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-gray-100">
                    {snapshot.queues.map((queue) => (
                      <tr
                        key={queue.name}
                        className={queue.name === "orders.dlq" ? "bg-rose-50/60" : ""}
                      >
                        <td className="whitespace-nowrap px-5 py-2.5 font-mono text-xs text-gray-900">
                          {queue.name}
                        </td>
                        <td className="px-5 py-2.5 text-gray-700">{queue.messages}</td>
                        <td className="px-5 py-2.5 text-gray-500">{queue.messagesReady}</td>
                        <td className="px-5 py-2.5 text-gray-500">
                          {queue.messagesUnacknowledged}
                        </td>
                        <td className="px-5 py-2.5 text-gray-500">{queue.consumers}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </section>

          <div className="mt-6 grid gap-6 lg:grid-cols-2">
            <section>
              <h2 className="text-sm font-semibold text-gray-900">Transiciones en vivo</h2>
              <p className="mt-1 text-xs text-gray-500">
                Recibidas por SSE, sin recargar la página.
              </p>
              {events.length === 0 ? (
                <p className="mt-3 rounded-xl border border-dashed border-gray-300 bg-white px-5 py-8 text-center text-sm text-gray-500">
                  Crea un pedido para ver sus transiciones aquí.
                </p>
              ) : (
                <ol className="mt-3 max-h-96 space-y-2 overflow-y-auto pe-1">
                  {events.map((event) => (
                    <li key={event.id}>
                      <button
                        type="button"
                        onClick={() => void search(event.correlationId)}
                        className="w-full rounded-lg border border-gray-200 bg-white px-4 py-3 text-left transition hover:border-emerald-300 hover:bg-emerald-50/40"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span className="font-mono text-xs font-medium text-gray-900">
                            {event.orderNumber}
                          </span>
                          <span className="text-[11px] text-gray-500">
                            {formatDateTime(event.createdAt)}
                          </span>
                        </div>
                        <div className="mt-1.5 flex flex-wrap items-center gap-2">
                          <SagaStatusPill status={event.status} />
                          <span className="font-mono text-[11px] text-gray-500">
                            {event.currentStep}
                          </span>
                        </div>
                        <p className="mt-1 truncate font-mono text-[10px] text-gray-400">
                          {event.correlationId}
                        </p>
                      </button>
                    </li>
                  ))}
                </ol>
              )}
            </section>

            <section>
              <h2 className="text-sm font-semibold text-gray-900">Historial por correlación</h2>
              <p className="mt-1 text-xs text-gray-500">
                Transiciones, eventos y reintentos de un proceso.
              </p>
              <form
                onSubmit={(event) => {
                  event.preventDefault();
                  void search(correlationId);
                }}
                className="mt-3 flex gap-2"
              >
                <input
                  value={correlationId}
                  onChange={(event) => setCorrelationId(event.target.value)}
                  placeholder="correlationId…"
                  aria-label="Identificador de correlación"
                  className="min-w-0 flex-1 rounded-md border border-gray-300 px-3 py-2 font-mono text-xs text-gray-900 shadow-sm focus:border-emerald-600 focus:outline-none focus:ring-1 focus:ring-emerald-600"
                />
                <button
                  type="submit"
                  className="rounded-md bg-emerald-700 px-4 py-2 text-sm font-medium text-white transition hover:bg-emerald-800"
                >
                  Buscar
                </button>
              </form>

              <div className="mt-4">
                {historyLoading ? (
                  <p className="text-sm text-gray-500">Consultando…</p>
                ) : historyError ? (
                  <p role="alert" className="rounded-lg bg-rose-50 px-4 py-3 text-sm text-rose-700">
                    {historyError}
                  </p>
                ) : history ? (
                  !history.found ? (
                    <p className="rounded-xl border border-dashed border-gray-300 bg-white px-5 py-8 text-center text-sm text-gray-500">
                      No hay información para esa correlación.
                    </p>
                  ) : (
                    <div className="space-y-5">
                      {history.warnings.map((warning) => (
                        <p
                          key={warning}
                          className="rounded-lg bg-amber-50 px-4 py-2 text-xs text-amber-800"
                        >
                          {warning}
                        </p>
                      ))}

                      <div>
                        <h3 className="text-xs font-semibold uppercase tracking-wide text-gray-500">
                          Transiciones ({history.transitions.length})
                        </h3>
                        <ol className="mt-2 border-s border-gray-200 ps-4">
                          {history.transitions.map((transition) => (
                            <li key={transition.id} className="relative pb-4 last:pb-0">
                              <span
                                aria-hidden="true"
                                className="absolute -start-[1.4rem] top-1.5 size-2.5 rounded-full bg-emerald-600 ring-2 ring-white"
                              />
                              <div className="flex flex-wrap items-center gap-2">
                                <SagaStatusPill status={transition.status} />
                                <span className="font-mono text-[11px] text-gray-500">
                                  {transition.currentStep}
                                </span>
                                <span className="text-[11px] text-gray-400">
                                  {formatDateTime(transition.createdAt)}
                                </span>
                              </div>
                              <p className="mt-1 font-mono text-[11px] text-gray-600">
                                {transition.orderNumber}
                              </p>
                              {transition.failureReason ? (
                                <p className="mt-1 text-xs text-rose-700">
                                  {transition.failureReason}
                                </p>
                              ) : null}
                            </li>
                          ))}
                        </ol>
                      </div>

                      <div>
                        <h3 className="text-xs font-semibold uppercase tracking-wide text-gray-500">
                          Eventos Outbox y reintentos
                        </h3>
                        {history.outboxEvents.length === 0 ? (
                          <p className="mt-1 text-xs text-gray-500">Sin eventos.</p>
                        ) : (
                          <div className="mt-2 overflow-x-auto rounded-lg border border-gray-200">
                            <table className="min-w-full divide-y divide-gray-200 text-xs">
                              <thead className="bg-gray-50 text-left text-gray-500">
                                <tr>
                                  <th scope="col" className="px-3 py-2 font-medium">Evento</th>
                                  <th scope="col" className="px-3 py-2 font-medium">Estado</th>
                                  <th scope="col" className="px-3 py-2 font-medium">Reintentos</th>
                                  <th scope="col" className="px-3 py-2 font-medium">Publicado</th>
                                </tr>
                              </thead>
                              <tbody className="divide-y divide-gray-100">
                                {history.outboxEvents.map((event) => (
                                  <tr key={event.id}>
                                    <td className="px-3 py-2 font-mono text-gray-900">
                                      {event.eventType}
                                    </td>
                                    <td className="px-3 py-2 text-gray-600">{event.status}</td>
                                    <td
                                      className={`px-3 py-2 ${
                                        event.retryCount > 0
                                          ? "font-semibold text-amber-700"
                                          : "text-gray-500"
                                      }`}
                                    >
                                      {event.retryCount}
                                    </td>
                                    <td className="px-3 py-2 text-gray-500">
                                      {event.publishedAt
                                        ? formatDateTime(event.publishedAt)
                                        : "pendiente"}
                                    </td>
                                  </tr>
                                ))}
                              </tbody>
                            </table>
                          </div>
                        )}
                      </div>

                      <div>
                        <h3 className="text-xs font-semibold uppercase tracking-wide text-gray-500">
                          Eventos Inbox procesados
                        </h3>
                        {history.inboxEvents.length === 0 ? (
                          <p className="mt-1 text-xs text-gray-500">Sin eventos.</p>
                        ) : (
                          <ul className="mt-2 divide-y divide-gray-100 rounded-lg border border-gray-200">
                            {history.inboxEvents.map((event) => (
                              <li key={event.id} className="flex justify-between gap-2 px-3 py-2">
                                <span className="font-mono text-[11px] text-gray-900">
                                  {event.eventType}
                                </span>
                                <span className="text-[11px] text-gray-500">
                                  {event.consumerName} · {formatDateTime(event.processedAt)}
                                </span>
                              </li>
                            ))}
                          </ul>
                        )}
                      </div>

                      {history.dlqMessages.length > 0 ? (
                        <div>
                          <h3 className="text-xs font-semibold uppercase tracking-wide text-gray-500">
                            Mensajes en DLQ
                          </h3>
                          <ul className="mt-2 space-y-1">
                            {history.dlqMessages.map((message, index) => (
                              <li
                                key={`${message.routingKey}-${index}`}
                                className="rounded-lg bg-rose-50 px-3 py-2 text-xs text-rose-800"
                              >
                                <span className="font-mono">{message.routingKey}</span>
                                {message.reason ? ` · ${message.reason}` : ""}
                              </li>
                            ))}
                          </ul>
                        </div>
                      ) : null}
                    </div>
                  )
                ) : (
                  <p className="text-sm text-gray-500">
                    Busca un correlationId o haz clic en una transición del feed.
                  </p>
                )}
              </div>
            </section>
          </div>
        </>
      ) : null}
    </div>
  );
}
