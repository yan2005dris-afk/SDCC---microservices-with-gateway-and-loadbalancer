/**
 * Tipos compartidos con los DTO del backend
 * (inventory-service y order-service, consumidos vía api-gateway).
 */

export type Product = {
  productCode: string;
  name: string;
  description: string;
  stock: number;
  unitPrice: number;
  reservedStock?: number;
};

/** Envelope estable de las respuestas paginadas del catálogo. */
export type PagedResponse<T> = {
  content: T[];
  totalElements: number;
  totalPages: number;
  currentPage: number;
  size: number;
};

export type OrderItem = {
  id: number;
  productCode: string;
  productName: string;
  quantity: number;
  unitPrice: number;
  subtotal: number;
};

export type Order = {
  id: number;
  orderNumber: string;
  customerName: string;
  customerEmail: string;
  totalAmount: number;
  status: string;
  createdAt: string;
  items: OrderItem[];
};

/** Vista pública del estado de una Saga de pedido. */
export type Saga = {
  orderNumber: string;
  status: string;
  currentStep: string;
  correlationId: string;
  failureReason: string | null;
  terminal: boolean;
  createdAt: string;
  updatedAt: string;
};

/** Cabeceras de trazabilidad que agrega order-service a cada respuesta. */
export type ResponseMeta = {
  instanceId: string | null;
  databaseNode: string | null;
  replicationLagMs: string | null;
};

/** Disponibilidad de un servicio o instancia reportada por el backend. */
export type ServiceAvailability = {
  name: string;
  kind: string;
  instance: string;
  status: string;
  latencyMs: number | null;
  detail: string | null;
};

/** Profundidad de una cola de RabbitMQ. */
export type QueueStatus = {
  name: string;
  messages: number;
  messagesReady: number;
  messagesUnacknowledged: number;
  consumers: number;
};

/** Instantánea del estado observable del sistema. */
export type MonitoringSnapshot = {
  generatedAt: string;
  services: ServiceAvailability[];
  processes: {
    orders: Record<string, number>;
    sagas: Record<string, number>;
  };
  queues: QueueStatus[];
  queueTotals: {
    pending: number;
    dlq: number;
  };
};

/** Transición de Saga recibida por SSE. */
export type SagaTransitionEvent = {
  id: number;
  orderNumber: string;
  correlationId: string;
  status: string;
  currentStep: string;
  failureReason: string | null;
  terminal: boolean;
  createdAt: string;
};

/** Historial consolidado de un proceso por su correlationId. */
export type CorrelationHistory = {
  correlationId: string;
  found: boolean;
  sagas: Saga[];
  orders: {
    id: number;
    orderNumber: string;
    customerName: string;
    status: string;
    totalAmount: number;
    createdAt: string;
  }[];
  transitions: {
    id: number;
    orderNumber: string;
    status: string;
    currentStep: string;
    failureReason: string | null;
    createdAt: string;
  }[];
  outboxEvents: {
    id: number;
    eventType: string;
    routingKey: string;
    status: string;
    retryCount: number;
    createdAt: string;
    publishedAt: string | null;
  }[];
  inboxEvents: {
    id: number;
    eventType: string;
    consumerName: string;
    processedAt: string;
  }[];
  dlqMessages: {
    routingKey: string;
    correlationId: string;
    reason: string;
  }[];
  warnings: string[];
};

export type CreateOrderPayload = {
  customerName?: string;
  customerEmail?: string;
  productCode: string;
  quantity: number;
};
