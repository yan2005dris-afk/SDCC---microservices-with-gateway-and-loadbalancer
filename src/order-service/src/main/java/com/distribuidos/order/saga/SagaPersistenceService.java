package com.distribuidos.order.saga;

import com.distribuidos.order.datasource.DbNode;
import com.distribuidos.order.datasource.ReadPolicy;
import com.distribuidos.order.datasource.RoutedReadExecutor;
import com.distribuidos.order.datasource.RoutedResult;
import com.distribuidos.order.datasource.RoutingContextHolder;
import com.distribuidos.order.dto.OrderSagaResponse;
import com.distribuidos.order.model.OrderSaga;
import com.distribuidos.order.model.OrderSagaTransition;
import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.model.OutboxStatus;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.distribuidos.order.repository.OrderSagaTransitionRepository;
import com.distribuidos.order.repository.OutboxEventRepository;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Persistencia transaccional del estado de la Saga y su Outbox en {@code orders_db}.
 *
 * <p>Garantiza que la transición de {@link OrderSaga} y el registro en {@link OutboxEvent} se
 * confirmen o reviertan en la misma transacción local en {@code PRIMARY}.
 */
@Service
public class SagaPersistenceService {

  private static final String AGGREGATE_TYPE_ORDER = "ORDER";
  private static final String DEFAULT_EVENT_VERSION = "v1";

  private final OrderSagaRepository sagaRepository;
  private final OutboxEventRepository outboxRepository;
  private final OrderSagaTransitionRepository transitionRepository;
  private final RoutedReadExecutor readExecutor;
  private final TransactionTemplate writeTransaction;

  /**
   * Crea el servicio de persistencia de Sagas.
   *
   * @param sagaRepository repositorio de estados de Saga.
   * @param outboxRepository repositorio de eventos Outbox.
   * @param transitionRepository repositorio de transiciones históricas.
   * @param readExecutor executor de lecturas enrutadas.
   * @param transactionManager gestor de transacciones.
   */
  public SagaPersistenceService(
      OrderSagaRepository sagaRepository,
      OutboxEventRepository outboxRepository,
      OrderSagaTransitionRepository transitionRepository,
      RoutedReadExecutor readExecutor,
      PlatformTransactionManager transactionManager) {
    this.sagaRepository = sagaRepository;
    this.outboxRepository = outboxRepository;
    this.transitionRepository = transitionRepository;
    this.readExecutor = readExecutor;
    this.writeTransaction = new TransactionTemplate(transactionManager);
  }

  /**
   * Persiste una transición de Saga y su evento Outbox en una única transacción local.
   *
   * @param orderNumber número de pedido.
   * @param status nuevo estado de la Saga.
   * @param currentStep paso actual ejecutado.
   * @param correlationId identificador de correlación.
   * @param failureReason motivo de fallo o compensación, o {@code null}.
   * @param outboxMessage evento pendiente para el Outbox.
   * @return estado actualizado de la Saga.
   */
  public OrderSagaResponse recordTransition(
      String orderNumber,
      SagaStatus status,
      String currentStep,
      String correlationId,
      String failureReason,
      OutboxMessage outboxMessage) {
    return recordTransitionWithHook(
        orderNumber, status, currentStep, correlationId, failureReason, outboxMessage, () -> {});
  }

  /**
   * Persiste una transición de Saga, su evento Outbox y una acción adicional dentro de la misma
   * transacción local.
   *
   * @param orderNumber número de pedido.
   * @param status nuevo estado de la Saga.
   * @param currentStep paso actual ejecutado.
   * @param correlationId identificador de correlación.
   * @param failureReason motivo de fallo o compensación, o {@code null}.
   * @param outboxMessage evento pendiente para el Outbox.
   * @param postSaveHook acción adicional dentro de la misma transacción.
   * @return estado actualizado de la Saga.
   */
  public OrderSagaResponse recordTransitionWithHook(
      String orderNumber,
      SagaStatus status,
      String currentStep,
      String correlationId,
      String failureReason,
      OutboxMessage outboxMessage,
      Runnable postSaveHook) {
    RoutingContextHolder.set(DbNode.PRIMARY);
    try {
      return writeTransaction.execute(
          tx -> {
            OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);
            OrderSaga saga =
                sagaRepository
                    .findByOrderNumber(orderNumber)
                    .orElseGet(
                        () -> {
                          OrderSaga created = new OrderSaga();
                          created.setOrderNumber(orderNumber);
                          return created;
                        });
            saga.setStatus(status);
            saga.setCurrentStep(currentStep);
            saga.setCorrelationId(correlationId);
            saga.setFailureReason(failureReason);
            saga.setUpdatedAt(now);
            OrderSaga savedSaga = sagaRepository.saveAndFlush(saga);

            OrderSagaTransition transition = new OrderSagaTransition();
            transition.setOrderNumber(orderNumber);
            transition.setCorrelationId(correlationId);
            transition.setStatus(status.name());
            transition.setCurrentStep(currentStep);
            transition.setFailureReason(failureReason);
            transition.setCreatedAt(now);
            transitionRepository.saveAndFlush(transition);

            if (outboxMessage != null) {
              OutboxEvent event = new OutboxEvent();
              event.setEventId(UUID.randomUUID().toString());
              event.setAggregateType(AGGREGATE_TYPE_ORDER);
              event.setAggregateId(orderNumber);
              event.setEventType(outboxMessage.eventType());
              event.setEventVersion(DEFAULT_EVENT_VERSION);
              event.setRoutingKey(outboxMessage.routingKey());
              event.setCorrelationId(correlationId);
              event.setPayload(outboxMessage.payloadJson());
              event.setStatus(OutboxStatus.PENDING);
              outboxRepository.saveAndFlush(event);
            }

            if (postSaveHook != null) {
              postSaveHook.run();
            }

            return OrderSagaResponse.from(savedSaga);
          });
    } finally {
      RoutingContextHolder.clear();
    }
  }

  /**
   * Consulta el estado de la Saga por {@code orderNumber} respetando la política de lectura.
   *
   * @param orderNumber número de pedido.
   * @param policy política de consistencia.
   * @return estado de la Saga, si existe, junto al nodo de BD consultado.
   */
  public RoutedResult<Optional<OrderSagaResponse>> findByOrderNumber(
      String orderNumber, ReadPolicy policy) {
    return readExecutor.execute(
        policy, () -> sagaRepository.findByOrderNumber(orderNumber).map(OrderSagaResponse::from));
  }
}
