package com.distribuidos.order.repository;

import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.model.OutboxStatus;
import jakarta.persistence.LockModeType;
import java.util.List;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

/** Repositorio JPA para los eventos pendientes o publicados del Outbox transaccional. */
@Repository
public interface OutboxEventRepository extends JpaRepository<OutboxEvent, Long> {
  List<OutboxEvent> findByAggregateIdOrderByCreatedAtAsc(String aggregateId);

  List<OutboxEvent> findByCorrelationIdOrderByCreatedAtAsc(String correlationId);

  List<OutboxEvent> findTop50ByStatusOrderByCreatedAtAsc(OutboxStatus status);

  @Lock(LockModeType.PESSIMISTIC_WRITE)
  @Query(
      "select event from OutboxEvent event "
          + "where event.status = :status order by event.createdAt asc, event.id asc")
  List<OutboxEvent> findByStatusForUpdateOrderByCreatedAtAscIdAsc(
      @Param("status") OutboxStatus status, Pageable pageable);
}
