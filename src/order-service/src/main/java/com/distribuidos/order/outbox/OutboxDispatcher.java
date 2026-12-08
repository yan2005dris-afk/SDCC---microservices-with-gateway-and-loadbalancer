package com.distribuidos.order.outbox;

import com.distribuidos.order.datasource.DbNode;
import com.distribuidos.order.datasource.RoutingContextHolder;
import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.model.OutboxStatus;
import com.distribuidos.order.repository.OutboxEventRepository;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.data.domain.PageRequest;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/** Despacha lotes de eventos pendientes y los conserva reintentables si RabbitMQ falla. */
@Component
@ConditionalOnProperty(name = "sdcc.outbox.enabled", havingValue = "true", matchIfMissing = true)
public class OutboxDispatcher {

  private static final Logger LOGGER = LoggerFactory.getLogger(OutboxDispatcher.class);

  private final OutboxEventRepository repository;
  private final OutboxPublisher publisher;
  private final OutboxProperties properties;
  private final TransactionTemplate transactionTemplate;

  public OutboxDispatcher(
      OutboxEventRepository repository,
      OutboxPublisher publisher,
      OutboxProperties properties,
      PlatformTransactionManager transactionManager) {
    this.repository = repository;
    this.publisher = publisher;
    this.properties = properties;
    this.transactionTemplate = new TransactionTemplate(transactionManager);
  }

  @Scheduled(fixedDelayString = "${sdcc.outbox.poll-interval:1s}")
  public void dispatchPendingEvents() {
    RoutingContextHolder.set(DbNode.PRIMARY);
    try {
      transactionTemplate.executeWithoutResult(
          transaction -> {
            List<OutboxEvent> pendingEvents =
                repository.findByStatusForUpdateOrderByCreatedAtAscIdAsc(
                    OutboxStatus.PENDING, PageRequest.of(0, properties.getBatchSize()));
            for (OutboxEvent event : pendingEvents) {
              dispatch(event);
            }
          });
    } catch (RuntimeException exception) {
      LOGGER.error(
          "Outbox dispatch cycle failed (errorType={})", exception.getClass().getSimpleName());
    } finally {
      RoutingContextHolder.clear();
    }
  }

  private void dispatch(OutboxEvent event) {
    try {
      publisher.publish(event);
      event.setStatus(OutboxStatus.PUBLISHED);
      event.setPublishedAt(OffsetDateTime.now(ZoneOffset.UTC));
    } catch (RuntimeException exception) {
      event.setRetryCount(event.getRetryCount() + 1);
      LOGGER.warn(
          "Outbox event remains pending (eventId={}, retryCount={})",
          event.getEventId(),
          event.getRetryCount());
    }
  }
}
