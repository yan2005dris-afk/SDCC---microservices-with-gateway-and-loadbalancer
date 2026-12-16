package com.distribuidos.order.repository;

import com.distribuidos.order.model.Order;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;

/** Repositorio JPA de pedidos. */
@Repository
public interface OrderRepository extends JpaRepository<Order, Long> {
  Optional<Order> findByOrderNumber(String orderNumber);

  List<Order> findByOrderNumberIn(Collection<String> orderNumbers);

  @Query("select o.status, count(o) from Order o group by o.status order by o.status")
  List<Object[]> countGroupedByStatus();
}
