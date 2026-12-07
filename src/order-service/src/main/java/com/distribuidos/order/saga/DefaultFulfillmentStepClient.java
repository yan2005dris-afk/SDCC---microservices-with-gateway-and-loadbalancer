package com.distribuidos.order.saga;

import com.distribuidos.order.model.OrderItem;
import java.util.List;
import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.stereotype.Component;

/**
 * Implementación por defecto de {@link FulfillmentStepClient} mientras {@code fulfillment-service}
 * se integra en su propio servicio.
 */
@Component
@ConditionalOnMissingBean(FulfillmentStepClient.class)
public class DefaultFulfillmentStepClient implements FulfillmentStepClient {

  @Override
  public FulfillmentResult prepare(
      String orderNumber, List<OrderItem> items, String correlationId) {
    return new FulfillmentResult("ful-" + orderNumber, "READY");
  }
}
