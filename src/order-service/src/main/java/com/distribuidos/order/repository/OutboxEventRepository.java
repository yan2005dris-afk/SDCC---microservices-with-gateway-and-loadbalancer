package com.distribuidos.order.repository;

import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.model.OutboxStatus;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

/** Repositorio JPA para los eventos pendientes o publicados del Outbox transaccional. */
@Repository
public interface OutboxEventRepository extends JpaRepository<OutboxEvent, Long> {
  List<OutboxEvent> findByAggregateIdOrderByCreatedAtAsc(String aggregateId);

  List<OutboxEvent> findTop50ByStatusOrderByCreatedAtAsc(OutboxStatus status);
}
