package com.distribuidos.order.controller;

import com.distribuidos.order.datasource.DbNode;
import com.distribuidos.order.datasource.ReadPolicy;
import com.distribuidos.order.datasource.RoutedResult;
import com.distribuidos.order.datasource.health.ReplicaStatusView;
import com.distribuidos.order.dto.OrderSagaResponse;
import com.distribuidos.order.observability.InstanceIdentity;
import com.distribuidos.order.saga.SagaPersistenceService;
import java.util.Optional;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** API REST para consultar el estado persistido de la Saga de un pedido. */
@RestController
@RequestMapping("/api/orders")
public class OrderSagaController {

  private static final String HEADER_INSTANCE_ID = "X-Instance-Id";
  private static final String HEADER_DATABASE_NODE = "X-Database-Node";
  private static final String HEADER_CONSISTENCY = "X-Consistency";
  private static final String HEADER_REPLICATION_LAG = "X-Replication-Lag-Ms";
  private static final String CRITICAL_CONSISTENCY = "critical";

  private final SagaPersistenceService sagaPersistenceService;
  private final InstanceIdentity instanceIdentity;
  private final ReplicaStatusView replicaStatus;

  /**
   * Crea el controlador de consulta de Sagas.
   *
   * @param sagaPersistenceService servicio de persistencia de Sagas.
   * @param instanceIdentity identidad de esta instancia.
   * @param replicaStatus estado de las réplicas.
   */
  public OrderSagaController(
      SagaPersistenceService sagaPersistenceService,
      InstanceIdentity instanceIdentity,
      ReplicaStatusView replicaStatus) {
    this.sagaPersistenceService = sagaPersistenceService;
    this.instanceIdentity = instanceIdentity;
    this.replicaStatus = replicaStatus;
  }

  /**
   * Consulta el estado de la Saga de un pedido. Con {@code X-Consistency: critical} lee del
   * primario.
   *
   * @param orderNumber número de pedido.
   * @param consistency política solicitada.
   * @return estado de la Saga o {@code 404}.
   */
  @GetMapping("/{orderNumber}/saga")
  public ResponseEntity<OrderSagaResponse> getSagaStatus(
      @PathVariable String orderNumber,
      @RequestHeader(value = HEADER_CONSISTENCY, defaultValue = "standard") String consistency) {
    ReadPolicy policy =
        CRITICAL_CONSISTENCY.equalsIgnoreCase(consistency)
            ? ReadPolicy.CRITICAL
            : ReadPolicy.ORDINARY;
    RoutedResult<Optional<OrderSagaResponse>> result =
        sagaPersistenceService.findByOrderNumber(orderNumber, policy);
    return result
        .value()
        .map(saga -> respond(HttpStatus.OK, result.node(), saga))
        .orElseGet(() -> respond(HttpStatus.NOT_FOUND, result.node(), null));
  }

  private <T> ResponseEntity<T> respond(HttpStatus status, DbNode node, T body) {
    ResponseEntity.BodyBuilder response =
        ResponseEntity.status(status)
            .header(HEADER_INSTANCE_ID, instanceIdentity.id())
            .header(HEADER_DATABASE_NODE, node.name());
    if (!node.isPrimary()) {
      replicaStatus
          .lagMs(node)
          .ifPresent(lag -> response.header(HEADER_REPLICATION_LAG, Long.toString(lag)));
    }
    return response.body(body);
  }
}
