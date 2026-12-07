package com.distribuidos.order.repository;

import com.distribuidos.order.model.OrderSaga;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

/** Repositorio JPA para el estado de las Sagas de pedidos. */
@Repository
public interface OrderSagaRepository extends JpaRepository<OrderSaga, Long> {
  Optional<OrderSaga> findByOrderNumber(String orderNumber);
}
