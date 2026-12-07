package com.distribuidos.order.saga;

import com.distribuidos.order.dto.CreateOrderRequest;
import com.distribuidos.order.dto.OrderResponse;
import com.distribuidos.order.loadbalancer.InventoryStockClient;
import com.distribuidos.order.loadbalancer.InventoryUnavailableException;
import com.distribuidos.order.loadbalancer.ReservedStock;
import com.distribuidos.order.model.Order;
import com.distribuidos.order.model.OrderItem;
import com.distribuidos.order.observability.MdcKeys;
import com.distribuidos.order.repository.OrderRepository;
import java.math.BigDecimal;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.stereotype.Service;

/**
 * Orquestador de la Saga de pedidos en {@code order-service}.
 *
 * <p>Coordina el flujo completo: creación en estado no terminal ({@code PENDING}/{@code STARTED}),
 * reserva de stock en {@code inventory-service}, autorización de pago en {@code payment-service},
 * preparación en {@code fulfillment-service} y compensación persistente e idempotente de inventario
 * ante cualquier fallo posterior a la reserva.
 */
@Service
public class OrderSagaOrchestrator {

  private static final Logger log = LoggerFactory.getLogger(OrderSagaOrchestrator.class);
  private static final String STATUS_PENDING = "PENDING";
  private static final String STATUS_CONFIRMED = "CONFIRMED";
  private static final String STATUS_CANCELLED = "CANCELLED";
  private static final String STATUS_REJECTED = "REJECTED";

  private final OrderRepository orderRepository;
  private final InventoryStockClient inventoryStockClient;
  private final SagaPersistenceService sagaPersistence;
  private final PaymentStepClient paymentStepClient;
  private final FulfillmentStepClient fulfillmentStepClient;

  /**
   * Crea el orquestador de Sagas.
   *
   * @param orderRepository repositorio de pedidos.
   * @param inventoryStockClient cliente REST hacia {@code inventory-service}.
   * @param sagaPersistence servicio de persistencia transaccional de Saga y Outbox.
   * @param paymentStepClient cliente hacia {@code payment-service}.
   * @param fulfillmentStepClient cliente hacia {@code fulfillment-service}.
   */
  public OrderSagaOrchestrator(
      OrderRepository orderRepository,
      InventoryStockClient inventoryStockClient,
      SagaPersistenceService sagaPersistence,
      PaymentStepClient paymentStepClient,
      FulfillmentStepClient fulfillmentStepClient) {
    this.orderRepository = orderRepository;
    this.inventoryStockClient = inventoryStockClient;
    this.sagaPersistence = sagaPersistence;
    this.paymentStepClient = paymentStepClient;
    this.fulfillmentStepClient = fulfillmentStepClient;
  }

  /**
   * Ejecuta la Saga completa para un pedido nuevo.
   *
   * @param request solicitud de pedido validada.
   * @param orderNumber número de pedido asignado.
   * @return pedido confirmado cuando todos los pasos de la Saga se completan.
   */
  public OrderResponse orchestrate(CreateOrderRequest request, String orderNumber) {
    String correlationId = resolveCorrelationId();
    log.info(
        "saga.start orderNumber={} product={} qty={} cid={}",
        orderNumber,
        request.productCode(),
        request.quantity(),
        correlationId);

    startOrderPending(request, orderNumber, correlationId);

    ReservedStock reservedStock;
    try {
      reservedStock =
          inventoryStockClient.reserve(request.productCode(), request.quantity(), orderNumber);
    } catch (InventoryUnavailableException ex) {
      if (ex.reservationMayExist()) {
        compensateAfterReservation(
            orderNumber, "Inventory unavailable after possible reservation", correlationId);
      } else {
        failBeforeReservation(
            orderNumber, "Inventory unavailable: " + ex.getMessage(), correlationId);
      }
      throw ex;
    } catch (RuntimeException ex) {
      failBeforeReservation(
          orderNumber, "Inventory rejected: " + ex.getClass().getSimpleName(), correlationId);
      throw ex;
    }

    Order reservedOrder =
        onInventoryReserved(orderNumber, reservedStock, request.quantity(), correlationId);

    executePaymentStep(
        orderNumber,
        reservedOrder.getCustomerEmail(),
        reservedOrder.getTotalAmount(),
        correlationId);

    executeFulfillmentStep(orderNumber, reservedOrder.getItems(), correlationId);

    return completeOrderSaga(orderNumber, correlationId);
  }

  private void startOrderPending(
      CreateOrderRequest request, String orderNumber, String correlationId) {
    Order pending = new Order();
    pending.setOrderNumber(orderNumber);
    pending.setCustomerName(request.resolvedCustomerName());
    pending.setCustomerEmail(request.resolvedCustomerEmail());
    pending.setStatus(STATUS_PENDING);
    pending.setTotalAmount(BigDecimal.ZERO);

    sagaPersistence.recordTransitionWithHook(
        orderNumber,
        SagaStatus.STARTED,
        "CREATE_ORDER",
        correlationId,
        null,
        new OutboxMessage("order.created", "order.created.v1", jsonPayload(orderNumber, "STARTED")),
        () -> orderRepository.save(pending));
  }

  private Order onInventoryReserved(
      String orderNumber, ReservedStock stock, int quantity, String correlationId) {
    BigDecimal subtotal = stock.unitPrice().multiply(BigDecimal.valueOf(quantity));
    final Order[] holder = new Order[1];

    sagaPersistence.recordTransitionWithHook(
        orderNumber,
        SagaStatus.INVENTORY_RESERVED,
        "RESERVE_INVENTORY",
        correlationId,
        null,
        new OutboxMessage(
            "order.inventory.reserved",
            "order.inventory.reserved.v1",
            jsonPayload(orderNumber, "INVENTORY_RESERVED")),
        () -> {
          Order order =
              orderRepository
                  .findByOrderNumber(orderNumber)
                  .orElseThrow(
                      () -> new IllegalStateException("Pedido no encontrado: " + orderNumber));
          order.setTotalAmount(subtotal);
          order.getItems().clear();
          OrderItem item = new OrderItem();
          item.setOrder(order);
          item.setProductCode(stock.productCode());
          item.setProductName(stock.productName());
          item.setQuantity(quantity);
          item.setUnitPrice(stock.unitPrice());
          item.setSubtotal(subtotal);
          order.getItems().add(item);
          holder[0] = orderRepository.save(order);
        });

    log.info(
        "saga.inventory_reserved orderNumber={} amount={} cid={}",
        orderNumber,
        subtotal,
        correlationId);
    return holder[0];
  }

  private void executePaymentStep(
      String orderNumber, String customerEmail, BigDecimal amount, String correlationId) {
    sagaPersistence.recordTransition(
        orderNumber,
        SagaStatus.PAYMENT_PENDING,
        "AUTHORIZE_PAYMENT",
        correlationId,
        null,
        new OutboxMessage(
            "order.payment.requested",
            "order.payment.requested.v1",
            jsonPayload(orderNumber, "PAYMENT_PENDING")));

    try {
      PaymentStepClient.PaymentResult result =
          paymentStepClient.authorize(orderNumber, customerEmail, amount, correlationId);
      if (result == null || !"AUTHORIZED".equalsIgnoreCase(result.status())) {
        String reason =
            "Payment rejected with status=" + (result == null ? "null" : result.status());
        String finalSagaStatus = compensateAfterReservation(orderNumber, reason, correlationId);
        throw new SagaStepRejectedException(orderNumber, finalSagaStatus, reason);
      }
      sagaPersistence.recordTransition(
          orderNumber,
          SagaStatus.PAYMENT_AUTHORIZED,
          "AUTHORIZE_PAYMENT",
          correlationId,
          null,
          new OutboxMessage(
              "order.payment.authorized",
              "order.payment.authorized.v1",
              jsonPayload(orderNumber, "PAYMENT_AUTHORIZED")));
      log.info(
          "saga.payment_authorized orderNumber={} paymentId={} cid={}",
          orderNumber,
          result.paymentId(),
          correlationId);
    } catch (SagaStepRejectedException ex) {
      throw ex;
    } catch (RuntimeException ex) {
      String reason = "Payment failed: " + ex.getMessage();
      String finalSagaStatus = compensateAfterReservation(orderNumber, reason, correlationId);
      throw new SagaStepRejectedException(orderNumber, finalSagaStatus, reason, ex);
    }
  }

  private void executeFulfillmentStep(
      String orderNumber, List<OrderItem> items, String correlationId) {
    sagaPersistence.recordTransition(
        orderNumber,
        SagaStatus.FULFILLMENT_PENDING,
        "PREPARE_ORDER",
        correlationId,
        null,
        new OutboxMessage(
            "order.fulfillment.requested",
            "order.fulfillment.requested.v1",
            jsonPayload(orderNumber, "FULFILLMENT_PENDING")));

    try {
      FulfillmentStepClient.FulfillmentResult result =
          fulfillmentStepClient.prepare(orderNumber, items, correlationId);
      if (result == null || !"READY".equalsIgnoreCase(result.status())) {
        String reason =
            "Fulfillment rejected with status=" + (result == null ? "null" : result.status());
        String finalSagaStatus = compensateAfterReservation(orderNumber, reason, correlationId);
        throw new SagaStepRejectedException(orderNumber, finalSagaStatus, reason);
      }
      log.info(
          "saga.fulfillment_ready orderNumber={} fulfillmentId={} cid={}",
          orderNumber,
          result.fulfillmentId(),
          correlationId);
    } catch (SagaStepRejectedException ex) {
      throw ex;
    } catch (RuntimeException ex) {
      String reason = "Fulfillment failed: " + ex.getMessage();
      String finalSagaStatus = compensateAfterReservation(orderNumber, reason, correlationId);
      throw new SagaStepRejectedException(orderNumber, finalSagaStatus, reason, ex);
    }
  }

  private OrderResponse completeOrderSaga(String orderNumber, String correlationId) {
    final OrderResponse[] responseHolder = new OrderResponse[1];
    sagaPersistence.recordTransitionWithHook(
        orderNumber,
        SagaStatus.COMPLETED,
        "COMPLETE_ORDER",
        correlationId,
        null,
        new OutboxMessage(
            "order.completed", "order.completed.v1", jsonPayload(orderNumber, "COMPLETED")),
        () -> {
          Order order =
              orderRepository
                  .findByOrderNumber(orderNumber)
                  .orElseThrow(
                      () -> new IllegalStateException("Pedido no encontrado: " + orderNumber));
          order.setStatus(STATUS_CONFIRMED);
          responseHolder[0] = OrderResponse.from(orderRepository.save(order));
        });
    log.info("saga.completed orderNumber={} cid={}", orderNumber, correlationId);
    return responseHolder[0];
  }

  private void failBeforeReservation(String orderNumber, String reason, String correlationId) {
    sagaPersistence.recordTransitionWithHook(
        orderNumber,
        SagaStatus.FAILED,
        "RESERVE_INVENTORY",
        correlationId,
        reason,
        new OutboxMessage("order.failed", "order.failed.v1", jsonPayload(orderNumber, "FAILED")),
        () ->
            orderRepository
                .findByOrderNumber(orderNumber)
                .ifPresent(
                    order -> {
                      order.setStatus(STATUS_REJECTED);
                      orderRepository.save(order);
                    }));
    log.warn("saga.failed orderNumber={} reason={} cid={}", orderNumber, reason, correlationId);
  }

  private String compensateAfterReservation(
      String orderNumber, String reason, String correlationId) {
    sagaPersistence.recordTransition(
        orderNumber,
        SagaStatus.COMPENSATING,
        "RELEASE_INVENTORY",
        correlationId,
        reason,
        new OutboxMessage(
            "order.compensation.requested",
            "order.compensation.requested.v1",
            jsonPayload(orderNumber, "COMPENSATING")));

    try {
      inventoryStockClient.release(orderNumber);
      sagaPersistence.recordTransitionWithHook(
          orderNumber,
          SagaStatus.COMPENSATED,
          "RELEASE_INVENTORY",
          correlationId,
          reason,
          new OutboxMessage(
              "order.compensated", "order.compensated.v1", jsonPayload(orderNumber, "COMPENSATED")),
          () ->
              orderRepository
                  .findByOrderNumber(orderNumber)
                  .ifPresent(
                      order -> {
                        order.setStatus(STATUS_CANCELLED);
                        orderRepository.save(order);
                      }));
      log.info(
          "saga.compensated orderNumber={} reason={} cid={}", orderNumber, reason, correlationId);
      return SagaStatus.COMPENSATED.name();
    } catch (RuntimeException ex) {
      String compensationFailure = reason + " | release failed: " + ex.getMessage();
      sagaPersistence.recordTransition(
          orderNumber,
          SagaStatus.FAILED,
          "RELEASE_INVENTORY",
          correlationId,
          compensationFailure,
          new OutboxMessage("order.failed", "order.failed.v1", jsonPayload(orderNumber, "FAILED")));
      log.error(
          "saga.compensation_failed orderNumber={} reason={} cid={}",
          orderNumber,
          compensationFailure,
          correlationId,
          ex);
      return SagaStatus.FAILED.name();
    }
  }

  private static String resolveCorrelationId() {
    String cid = MDC.get(MdcKeys.CORRELATION_ID);
    return (cid == null || cid.isBlank()) ? "cid-" + UUID.randomUUID() : cid;
  }

  private static String jsonPayload(String orderNumber, String status) {
    return "{\"orderNumber\":\"" + orderNumber + "\",\"status\":\"" + status + "\"}";
  }
}
