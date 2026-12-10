package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.distribuidos.order.datasource.RoutedReadExecutor;
import com.distribuidos.order.dto.CreateOrderRequest;
import com.distribuidos.order.dto.OrderResponse;
import com.distribuidos.order.loadbalancer.InventoryStockClient;
import com.distribuidos.order.loadbalancer.ReservedStock;
import com.distribuidos.order.loadbalancer.StockUnavailableException;
import com.distribuidos.order.model.Order;
import com.distribuidos.order.model.OrderSaga;
import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.observability.MdcKeys;
import com.distribuidos.order.repository.OrderRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.distribuidos.order.repository.OrderSagaTransitionRepository;
import com.distribuidos.order.repository.OutboxEventRepository;
import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import org.slf4j.MDC;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.SimpleTransactionStatus;

/** Pruebas unitarias del orquestador de Saga y compensación de inventario (I4). */
class OrderSagaOrchestratorTest {

  private static final ReservedStock LAPTOP =
      new ReservedStock("PROD-001", "Laptop Dell XPS 15", new BigDecimal("1899.99"));

  private OrderRepository orderRepository;
  private OrderSagaRepository sagaRepository;
  private OutboxEventRepository outboxRepository;
  private InventoryStockClient inventoryClient;
  private PaymentStepClient paymentClient;
  private FulfillmentStepClient fulfillmentClient;
  private OrderSagaOrchestrator orchestrator;

  private Order storedOrder;
  private OrderSaga storedSaga;
  private List<SagaStatus> recordedTransitions;

  @BeforeEach
  void setUp() {
    orderRepository = mock(OrderRepository.class);
    sagaRepository = mock(OrderSagaRepository.class);
    outboxRepository = mock(OutboxEventRepository.class);
    inventoryClient = mock(InventoryStockClient.class);
    paymentClient = mock(PaymentStepClient.class);
    fulfillmentClient = mock(FulfillmentStepClient.class);

    PlatformTransactionManager txManager = mock(PlatformTransactionManager.class);
    when(txManager.getTransaction(any())).thenReturn(new SimpleTransactionStatus());
    RoutedReadExecutor readExecutor = mock(RoutedReadExecutor.class);

    recordedTransitions = new ArrayList<>();
    when(orderRepository.save(any(Order.class)))
        .thenAnswer(
            inv -> {
              storedOrder = inv.getArgument(0);
              return storedOrder;
            });
    when(orderRepository.findByOrderNumber(anyString()))
        .thenAnswer(inv -> Optional.ofNullable(storedOrder));

    when(sagaRepository.findByOrderNumber(anyString()))
        .thenAnswer(inv -> Optional.ofNullable(storedSaga));
    when(sagaRepository.saveAndFlush(any(OrderSaga.class)))
        .thenAnswer(
            inv -> {
              storedSaga = inv.getArgument(0);
              recordedTransitions.add(storedSaga.getStatus());
              return storedSaga;
            });
    when(outboxRepository.saveAndFlush(any(OutboxEvent.class)))
        .thenAnswer(inv -> inv.getArgument(0));
    OrderSagaTransitionRepository transitionRepository = mock(OrderSagaTransitionRepository.class);

    SagaPersistenceService persistence =
        new SagaPersistenceService(
            sagaRepository, outboxRepository, transitionRepository, readExecutor, txManager);
    orchestrator =
        new OrderSagaOrchestrator(
            orderRepository, inventoryClient, persistence, paymentClient, fulfillmentClient);
    MDC.put(MdcKeys.CORRELATION_ID, "cid-test-42");
  }

  @AfterEach
  void tearDown() {
    MDC.clear();
  }

  private static CreateOrderRequest sampleRequest() {
    return new CreateOrderRequest("Ana", "ana@test.com", "PROD-001", 2);
  }

  @Test
  void happyPathReachesCompletedOnlyAfterAllSteps() {
    when(inventoryClient.reserve("PROD-001", 2, "ORD-SAGA-1")).thenReturn(LAPTOP);
    when(paymentClient.authorize(
            eq("ORD-SAGA-1"), eq("ana@test.com"), any(BigDecimal.class), eq("cid-test-42")))
        .thenReturn(new PaymentStepClient.PaymentResult("pay-1", "AUTHORIZED"));
    when(fulfillmentClient.prepare(eq("ORD-SAGA-1"), any(), eq("cid-test-42")))
        .thenReturn(new FulfillmentStepClient.FulfillmentResult("ful-1", "READY"));

    OrderResponse response = orchestrator.orchestrate(sampleRequest(), "ORD-SAGA-1");

    assertThat(response.status()).isEqualTo("CONFIRMED");
    assertThat(response.totalAmount()).isEqualByComparingTo("3799.98");
    assertThat(recordedTransitions)
        .containsExactly(
            SagaStatus.STARTED,
            SagaStatus.INVENTORY_RESERVED,
            SagaStatus.PAYMENT_PENDING,
            SagaStatus.PAYMENT_AUTHORIZED,
            SagaStatus.FULFILLMENT_PENDING,
            SagaStatus.COMPLETED);
    verify(inventoryClient, never()).release(anyString());
  }

  @Test
  void paymentRejectionCompensatesInventoryAndMarksSagaCompensated() {
    when(inventoryClient.reserve("PROD-001", 2, "ORD-SAGA-2")).thenReturn(LAPTOP);
    when(paymentClient.authorize(anyString(), anyString(), any(), eq("cid-test-42")))
        .thenReturn(new PaymentStepClient.PaymentResult("pay-2", "REJECTED"));

    assertThatThrownBy(() -> orchestrator.orchestrate(sampleRequest(), "ORD-SAGA-2"))
        .isInstanceOf(SagaStepRejectedException.class)
        .hasMessageContaining("REJECTED");

    InOrder order = inOrder(inventoryClient, fulfillmentClient);
    order.verify(inventoryClient).reserve("PROD-001", 2, "ORD-SAGA-2");
    order.verify(inventoryClient).release("ORD-SAGA-2");
    verify(fulfillmentClient, never()).prepare(anyString(), any(), anyString());

    assertThat(storedOrder.getStatus()).isEqualTo("CANCELLED");
    assertThat(storedSaga.getStatus()).isEqualTo(SagaStatus.COMPENSATED);
    assertThat(recordedTransitions)
        .containsExactly(
            SagaStatus.STARTED,
            SagaStatus.INVENTORY_RESERVED,
            SagaStatus.PAYMENT_PENDING,
            SagaStatus.COMPENSATING,
            SagaStatus.COMPENSATED);
  }

  @Test
  void fulfillmentFailureCompensatesInventoryAndMarksSagaCompensated() {
    when(inventoryClient.reserve("PROD-001", 2, "ORD-SAGA-3")).thenReturn(LAPTOP);
    when(paymentClient.authorize(anyString(), anyString(), any(), eq("cid-test-42")))
        .thenReturn(new PaymentStepClient.PaymentResult("pay-3", "AUTHORIZED"));
    when(fulfillmentClient.prepare(eq("ORD-SAGA-3"), any(), eq("cid-test-42")))
        .thenThrow(new RuntimeException("gRPC UNAVAILABLE"));

    assertThatThrownBy(() -> orchestrator.orchestrate(sampleRequest(), "ORD-SAGA-3"))
        .isInstanceOf(SagaStepRejectedException.class)
        .hasMessageContaining("gRPC UNAVAILABLE");

    verify(inventoryClient).release("ORD-SAGA-3");
    assertThat(storedOrder.getStatus()).isEqualTo("CANCELLED");
    assertThat(storedSaga.getStatus()).isEqualTo(SagaStatus.COMPENSATED);
  }

  @Test
  void stockUnavailableBeforeReservationFailsWithoutReleasing() {
    when(inventoryClient.reserve(anyString(), anyInt(), anyString()))
        .thenThrow(new StockUnavailableException("PROD-001", 0));

    assertThatThrownBy(() -> orchestrator.orchestrate(sampleRequest(), "ORD-SAGA-4"))
        .isInstanceOf(StockUnavailableException.class);

    verify(inventoryClient, never()).release(anyString());
    assertThat(storedOrder.getStatus()).isEqualTo("REJECTED");
    assertThat(storedSaga.getStatus()).isEqualTo(SagaStatus.FAILED);
  }

  @Test
  void releaseFailureDuringCompensationMarksSagaFailed() {
    when(inventoryClient.reserve("PROD-001", 2, "ORD-SAGA-5")).thenReturn(LAPTOP);
    when(paymentClient.authorize(anyString(), anyString(), any(), eq("cid-test-42")))
        .thenReturn(new PaymentStepClient.PaymentResult("pay-5", "REJECTED"));
    doThrow(new RuntimeException("inventory down")).when(inventoryClient).release("ORD-SAGA-5");

    assertThatThrownBy(() -> orchestrator.orchestrate(sampleRequest(), "ORD-SAGA-5"))
        .isInstanceOf(SagaStepRejectedException.class)
        .satisfies(
            ex -> assertThat(((SagaStepRejectedException) ex).sagaStatus()).isEqualTo("FAILED"));

    assertThat(storedSaga.getStatus()).isEqualTo(SagaStatus.FAILED);
    assertThat(storedSaga.getFailureReason()).contains("release failed: inventory down");
  }
}
