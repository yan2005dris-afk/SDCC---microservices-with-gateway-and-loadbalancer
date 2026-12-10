import { formatDateTime } from "../lib/format";
import type { Saga } from "../types";
import { OrderStatusBadge } from "./OrderStatusBadge";

/** Ruta feliz conocida de la saga (SagaStatus del backend). */
const HAPPY_PATH = [
  "STARTED",
  "INVENTORY_RESERVED",
  "PAYMENT_PENDING",
  "PAYMENT_AUTHORIZED",
  "FULFILLMENT_PENDING",
  "COMPLETED",
] as const;

const STEP_LABELS: Record<string, string> = {
  STARTED: "Saga iniciada",
  INVENTORY_RESERVED: "Inventario reservado",
  PAYMENT_PENDING: "Pago pendiente",
  PAYMENT_AUTHORIZED: "Pago autorizado",
  FULFILLMENT_PENDING: "Preparación pendiente",
  COMPLETED: "Pedido completado",
};

const COMPENSATION_STATUSES = new Set(["COMPENSATING", "COMPENSATED", "FAILED"]);

export function SagaTimeline({ saga }: { saga: Saga }) {
  const currentIndex = HAPPY_PATH.indexOf(saga.status as (typeof HAPPY_PATH)[number]);
  const isCompensation = COMPENSATION_STATUSES.has(saga.status);

  return (
    <div className="rounded-xl border border-gray-200 bg-white p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2">
          <h3 className="text-sm font-semibold text-gray-900">Saga del pedido</h3>
          <OrderStatusBadge status={saga.status} />
          {saga.terminal ? (
            <span className="rounded-full bg-gray-100 px-2 py-0.5 text-[11px] font-medium text-gray-600">
              Terminal
            </span>
          ) : (
            <span className="inline-flex items-center gap-1 rounded-full bg-sky-50 px-2 py-0.5 text-[11px] font-medium text-sky-700">
              <span className="size-1.5 animate-pulse rounded-full bg-sky-500" />
              En curso · refresco cada 3 s
            </span>
          )}
        </div>
        <p className="text-xs text-gray-500">Actualizada: {formatDateTime(saga.updatedAt)}</p>
      </div>

      <dl className="mt-4 grid gap-x-6 gap-y-2 text-xs text-gray-600 sm:grid-cols-2">
        <div className="flex gap-1">
          <dt className="font-medium text-gray-500">Paso actual:</dt>
          <dd className="font-mono">{saga.currentStep || "—"}</dd>
        </div>
        <div className="flex gap-1">
          <dt className="font-medium text-gray-500">Correlación:</dt>
          <dd className="truncate font-mono">{saga.correlationId || "—"}</dd>
        </div>
      </dl>

      {isCompensation ? (
        <div className="mt-4 rounded-lg border border-violet-200 bg-violet-50 p-4 text-sm text-violet-800">
          <p className="font-medium">La saga entró en compensación</p>
          <p className="mt-1 text-violet-700">
            {saga.failureReason ?? "Sin motivo de fallo registrado."}
          </p>
        </div>
      ) : (
        <ol className="mt-5 space-y-3">
          {HAPPY_PATH.map((step, index) => {
            const state =
              currentIndex < 0
                ? "pending"
                : index < currentIndex
                  ? "done"
                  : index === currentIndex
                    ? "active"
                    : "pending";
            return (
              <li key={step} className="flex items-center gap-3">
                <span
                  className={`flex size-6 shrink-0 items-center justify-center rounded-full text-[11px] font-bold ${
                    state === "done"
                      ? "bg-emerald-700 text-white"
                      : state === "active"
                        ? "border-2 border-emerald-700 bg-emerald-50 text-emerald-700"
                        : "border border-gray-300 bg-white text-gray-400"
                  }`}
                >
                  {state === "done" ? "✓" : index + 1}
                </span>
                <span
                  className={`text-sm ${
                    state === "pending" ? "text-gray-400" : "text-gray-900"
                  }`}
                >
                  {STEP_LABELS[step] ?? step}
                  {state === "active" ? (
                    <span className="ms-2 text-xs font-medium text-emerald-700">en curso</span>
                  ) : null}
                </span>
              </li>
            );
          })}
        </ol>
      )}

      {saga.failureReason && !isCompensation ? (
        <p className="mt-4 rounded-lg bg-rose-50 p-3 text-xs text-rose-700">
          {saga.failureReason}
        </p>
      ) : null}
    </div>
  );
}
