package com.distribuidos.order.saga;

import com.distribuidos.order.datasource.DbNode;
import com.distribuidos.order.datasource.RoutingContextHolder;
import com.distribuidos.order.model.InboxProcessedEvent;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Servicio de Inbox idempotente basado en restricción única sobre {@code event_id}.
 *
 * <p>Si un {@code eventId} ya fue registrado en {@code inbox_processed_events}, evita ejecutar la
 * lógica de negocio por segunda vez.
 */
@Service
public class IdempotentInboxService {

  private static final Logger log = LoggerFactory.getLogger(IdempotentInboxService.class);

  private final InboxProcessedEventRepository inboxRepository;
  private final TransactionTemplate writeTransaction;

  /**
   * Crea el servicio de Inbox idempotente.
   *
   * @param inboxRepository repositorio de eventos procesados.
   * @param transactionManager gestor de transacciones.
   */
  public IdempotentInboxService(
      InboxProcessedEventRepository inboxRepository,
      PlatformTransactionManager transactionManager) {
    this.inboxRepository = inboxRepository;
    this.writeTransaction = new TransactionTemplate(transactionManager);
  }

  /**
   * Registra y procesa un evento de forma idempotente dentro de una única transacción local.
   *
   * @param eventId identificador único del evento.
   * @param eventType tipo del evento.
   * @param consumerName nombre del consumidor.
   * @param correlationId identificador de correlación.
   * @param action acción de negocio a ejecutar solo la primera vez.
   * @return {@code true} si el evento se procesó por primera vez; {@code false} si era duplicado.
   */
  public boolean processIdempotently(
      String eventId,
      String eventType,
      String consumerName,
      String correlationId,
      Runnable action) {
    if (inboxRepository.existsByEventId(eventId)) {
      log.info(
          "inbox.duplicate eventId={} consumer={} cid={}", eventId, consumerName, correlationId);
      return false;
    }

    RoutingContextHolder.set(DbNode.PRIMARY);
    try {
      Boolean processed =
          writeTransaction.execute(
              tx -> {
                InboxProcessedEvent entry = new InboxProcessedEvent();
                entry.setEventId(eventId);
                entry.setEventType(eventType);
                entry.setConsumerName(consumerName);
                entry.setCorrelationId(correlationId);
                inboxRepository.saveAndFlush(entry);
                if (action != null) {
                  action.run();
                }
                return Boolean.TRUE;
              });
      return Boolean.TRUE.equals(processed);
    } catch (DataIntegrityViolationException ex) {
      log.info(
          "inbox.duplicate_concurrent eventId={} consumer={} cid={}",
          eventId,
          consumerName,
          correlationId);
      return false;
    } finally {
      RoutingContextHolder.clear();
    }
  }
}
