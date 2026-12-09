package com.distribuidos.order.saga;

import com.distribuidos.order.datasource.DbNode;
import com.distribuidos.order.datasource.RoutingContextHolder;
import com.distribuidos.order.model.InboxProcessedEvent;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import org.hibernate.exception.ConstraintViolationException;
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
    return processIdempotently(
        new InboxEventMetadata(eventId, eventType, consumerName, correlationId, null, null),
        action);
  }

  public boolean processIdempotently(InboxEventMetadata meta, Runnable action) {
    RoutingContextHolder.set(DbNode.PRIMARY);
    try {
      Boolean processed =
          writeTransaction.execute(
              tx -> {
                if (inboxRepository.existsByEventId(meta.eventId())) {
                  log.info(
                      "inbox.duplicate eventId={} consumer={} cid={}",
                      meta.eventId(),
                      meta.consumerName(),
                      meta.correlationId());
                  return Boolean.FALSE;
                }
                InboxProcessedEvent entry = new InboxProcessedEvent();
                entry.setEventId(meta.eventId());
                entry.setEventType(meta.eventType());
                entry.setConsumerName(meta.consumerName());
                entry.setCorrelationId(meta.correlationId());
                entry.setOccurredAt(meta.occurredAt());
                entry.setAggregateId(meta.aggregateId());
                inboxRepository.saveAndFlush(entry);
                if (action != null) {
                  action.run();
                }
                return Boolean.TRUE;
              });
      return Boolean.TRUE.equals(processed);
    } catch (DataIntegrityViolationException ex) {
      if (!isUniqueViolation(ex) || !inboxRepository.existsByEventId(meta.eventId())) {
        throw ex;
      }
      log.info(
          "inbox.duplicate_concurrent eventId={} consumer={} cid={}",
          meta.eventId(),
          meta.consumerName(),
          meta.correlationId());
      return false;
    } finally {
      RoutingContextHolder.clear();
    }
  }

  /**
   * Solo SQLState 23505 (unique violation) en la cadena. El nombre de la constraint no se usa: lo
   * genera el DDL que creó la tabla (PostgreSQL vs Hibernate) y no es un contrato estable. El
   * llamador confirma el duplicado re-consultando {@code existsByEventId} tras la violación, que
   * solo puede observarse cuando la transacción ganadora ya confirmó su fila.
   */
  private boolean isUniqueViolation(DataIntegrityViolationException error) {
    for (Throwable cause = error.getCause(); cause != null; cause = cause.getCause()) {
      if (cause instanceof ConstraintViolationException violation
          && "23505".equals(violation.getSQLState())) {
        return true;
      }
      if (cause instanceof java.sql.SQLException sqlException
          && "23505".equals(sqlException.getSQLState())) {
        return true;
      }
    }
    return false;
  }
}
