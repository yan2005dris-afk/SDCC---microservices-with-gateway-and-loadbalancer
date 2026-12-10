package com.distribuidos.order.repository;

import com.distribuidos.order.model.OrderSagaTransition;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;

/** Repositorio de transiciones históricas de Saga (monitoreo y stream SSE). */
@Repository
public interface OrderSagaTransitionRepository extends JpaRepository<OrderSagaTransition, Long> {

  List<OrderSagaTransition> findTop200ByIdGreaterThanOrderByIdAsc(Long id);

  List<OrderSagaTransition> findTop200ByOrderNumberAndIdGreaterThanOrderByIdAsc(
      String orderNumber, Long id);

  List<OrderSagaTransition> findByCorrelationIdOrderByIdAsc(String correlationId);

  @Query("select coalesce(max(t.id), 0) from OrderSagaTransition t")
  long findLatestId();
}
