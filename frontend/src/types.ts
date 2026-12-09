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

export type CreateOrderPayload = {
  customerName?: string;
  customerEmail?: string;
  productCode: string;
  quantity: number;
};
