package com.distribuidos.order.saga;

import com.distribuidos.order.model.OrderItem;
import java.util.List;

/** Puerto de integración hacia {@code fulfillment-service} (Go gRPC). */
public interface FulfillmentStepClient {

  /**
   * Solicita la preparación de un pedido.
   *
   * @param orderNumber número de pedido.
   * @param items ítems del pedido.
   * @param correlationId identificador de correlación.
   * @return resultado de preparación.
   * @throws SagaStepRejectedException si la preparación falla o es rechazada.
   */
  FulfillmentResult prepare(String orderNumber, List<OrderItem> items, String correlationId);

  /**
   * Resultado de preparación del pedido.
   *
   * @param fulfillmentId identificador de preparación.
   * @param status estado de preparación.
   */
  record FulfillmentResult(String fulfillmentId, String status) {}
}
