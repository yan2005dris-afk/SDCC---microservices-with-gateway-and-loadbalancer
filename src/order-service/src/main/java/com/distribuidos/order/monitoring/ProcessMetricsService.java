package com.distribuidos.order.monitoring;

import com.distribuidos.order.repository.OrderRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;

/** Agregados de procesos (pedidos y Sagas) por estado, leídos de {@code orders_db}. */
@Service
public class ProcessMetricsService {

  private final OrderRepository orderRepository;
  private final OrderSagaRepository sagaRepository;

  /**
   * Crea el servicio de métricas de procesos.
   *
   * @param orderRepository repositorio de pedidos.
   * @param sagaRepository repositorio de Sagas.
   */
  public ProcessMetricsService(
      OrderRepository orderRepository, OrderSagaRepository sagaRepository) {
    this.orderRepository = orderRepository;
    this.sagaRepository = sagaRepository;
  }

  /**
   * Cuenta pedidos y Sagas por estado.
   *
   * @return agregados en orden alfabético de estado.
   */
  public MonitoringSnapshot.ProcessCounts counts() {
    return new MonitoringSnapshot.ProcessCounts(
        grouped(orderRepository.countGroupedByStatus()),
        grouped(sagaRepository.countGroupedByStatus()));
  }

  private static Map<String, Long> grouped(List<Object[]> rows) {
    Map<String, Long> counts = new LinkedHashMap<>();
    for (Object[] row : rows) {
      counts.put(String.valueOf(row[0]), ((Number) row[1]).longValue());
    }
    return counts;
  }
}
