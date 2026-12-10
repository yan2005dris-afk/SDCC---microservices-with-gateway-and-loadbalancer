package com.distribuidos.order.repository;

import com.distribuidos.order.model.InboxProcessedEvent;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

/** Repositorio JPA para el Inbox idempotente de eventos consumidos. */
@Repository
public interface InboxProcessedEventRepository extends JpaRepository<InboxProcessedEvent, Long> {
  boolean existsByEventId(String eventId);

  Optional<InboxProcessedEvent> findByEventId(String eventId);

  List<InboxProcessedEvent> findByCorrelationIdOrderByProcessedAtAsc(String correlationId);
}
