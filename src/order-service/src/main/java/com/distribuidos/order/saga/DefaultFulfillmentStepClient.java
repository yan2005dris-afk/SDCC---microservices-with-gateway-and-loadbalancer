package com.distribuidos.order.saga;

import com.distribuidos.order.model.OrderItem;
import java.util.List;

/**
 * Implementación por defecto de {@link FulfillmentStepClient} mientras {@code fulfillment-service}
 * se integra en su propio servicio.
 */
public class DefaultFulfillmentStepClient implements FulfillmentStepClient {

  @Override
  public FulfillmentResult prepare(
      String orderNumber, List<OrderItem> items, String correlationId) {
    return new FulfillmentResult("ful-" + orderNumber, "READY");
  }
}
