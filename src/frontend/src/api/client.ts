import type {
  CorrelationHistory,
  CreateOrderPayload,
  MonitoringSnapshot,
  Order,
  PagedResponse,
  Product,
  ResponseMeta,
  Saga,
} from "../types";

export type ApiResult<T> = {
  data: T;
  meta: ResponseMeta;
  status: number;
};

export class ApiError extends Error {
  readonly status: number;

  constructor(status: number, message: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
  }
}

function readMeta(response: Response): ResponseMeta {
  return {
    instanceId: response.headers.get("X-Instance-Id"),
    databaseNode: response.headers.get("X-Database-Node"),
    replicationLagMs: response.headers.get("X-Replication-Lag-Ms"),
  };
}

async function readErrorMessage(response: Response): Promise<string> {
  const text = await response.text();
  if (!text) return `Error ${response.status}`;
  try {
    const body = JSON.parse(text) as Record<string, unknown>;
    const message = body.message ?? body.detail ?? body.error;
    if (typeof message === "string" && message.trim()) return message;
  } catch {
    // El backend también puede responder texto plano.
  }
  return text;
}

async function request<T>(path: string, init?: RequestInit): Promise<ApiResult<T>> {
  let response: Response;
  try {
    response = await fetch(`/api${path}`, init);
  } catch {
    throw new ApiError(0, "No se pudo conectar con el servidor. ¿Está levantado el stack?");
  }

  if (!response.ok) {
    throw new ApiError(response.status, await readErrorMessage(response));
  }

  const data =
    response.status === 204 ? (undefined as T) : ((await response.json()) as T);
  return { data, meta: readMeta(response), status: response.status };
}

/** Cliente tipado del backend expuesto por api-gateway bajo /api. */
export const api = {
  listInventory: (page: number, size: number, sort: string) =>
    request<PagedResponse<Product>>(
      `/inventory?page=${page}&size=${size}&sort=${encodeURIComponent(sort)}`,
    ),

  getProduct: (productCode: string) =>
    request<Product>(`/inventory/${encodeURIComponent(productCode)}`),

  createOrder: (payload: CreateOrderPayload, idempotencyKey: string) =>
    request<Order>("/orders", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Idempotency-Key": idempotencyKey,
      },
      body: JSON.stringify(payload),
    }),

  listOrders: () => request<Order[]>("/orders"),

  getOrder: (id: number, critical = false) =>
    request<Order>(`/orders/${id}`, {
      headers: critical ? { "X-Consistency": "critical" } : undefined,
    }),

  getSaga: (orderNumber: string) =>
    request<Saga>(`/orders/${encodeURIComponent(orderNumber)}/saga`),

  getMonitoringSnapshot: () => request<MonitoringSnapshot>("/orders/monitoring/snapshot"),

  getCorrelationHistory: (correlationId: string) =>
    request<CorrelationHistory>(
      `/orders/monitoring/correlations/${encodeURIComponent(correlationId)}`,
    ),
};
