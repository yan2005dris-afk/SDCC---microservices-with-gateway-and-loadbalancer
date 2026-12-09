package com.distribuidos.order.saga;

import com.distribuidos.order.model.OrderItem;
import java.util.List;

/** Fake for tests that need a fulfillment step without calling the Go service. */
public class DefaultFulfillmentStepClient implements FulfillmentStepClient {

  @Override
  public FulfillmentResult prepare(
      String orderNumber, List<OrderItem> items, String correlationId) {
    return new FulfillmentResult("ful-" + orderNumber, "READY");
  }
}
