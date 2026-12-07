package com.distribuidos.order.controller;

import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.distribuidos.order.datasource.DbNode;
import com.distribuidos.order.datasource.ReadPolicy;
import com.distribuidos.order.datasource.RoutedResult;
import com.distribuidos.order.datasource.health.ReplicaStatusView;
import com.distribuidos.order.dto.OrderSagaResponse;
import com.distribuidos.order.observability.InstanceIdentity;
import com.distribuidos.order.saga.SagaPersistenceService;
import java.time.OffsetDateTime;
import java.util.Optional;
import java.util.OptionalLong;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

/** Pruebas web para {@link OrderSagaController}. */
@WebMvcTest(OrderSagaController.class)
@Import(InstanceIdentity.class)
@TestPropertySource(properties = "INSTANCE_ID=order-service-1:8081")
class OrderSagaControllerTest {

  private static final DbNode REPLICA_1 = new DbNode("REPLICA_1");

  @Autowired private MockMvc mvc;
  @MockitoBean private ReplicaStatusView replicaStatus;
  @MockitoBean private SagaPersistenceService sagaPersistenceService;

  @Test
  void returnsIntermediateSagaStateFromReplica() throws Exception {
    OrderSagaResponse response =
        new OrderSagaResponse(
            "ORD-100",
            "INVENTORY_RESERVED",
            "RESERVE_INVENTORY",
            "cid-100",
            null,
            false,
            OffsetDateTime.parse("2026-12-07T15:00:00Z"),
            OffsetDateTime.parse("2026-12-07T15:00:01Z"));
    when(sagaPersistenceService.findByOrderNumber("ORD-100", ReadPolicy.ORDINARY))
        .thenReturn(new RoutedResult<>(Optional.of(response), REPLICA_1, 1));
    when(replicaStatus.lagMs(REPLICA_1)).thenReturn(OptionalLong.of(3L));

    mvc.perform(get("/api/orders/ORD-100/saga"))
        .andExpect(status().isOk())
        .andExpect(header().string("X-Instance-Id", "order-service-1:8081"))
        .andExpect(header().string("X-Database-Node", "REPLICA_1"))
        .andExpect(header().string("X-Replication-Lag-Ms", "3"))
        .andExpect(jsonPath("$.orderNumber").value("ORD-100"))
        .andExpect(jsonPath("$.status").value("INVENTORY_RESERVED"))
        .andExpect(jsonPath("$.terminal").value(false));
  }

  @Test
  void returnsTerminalSagaStateFromPrimaryWhenCriticalConsistency() throws Exception {
    OrderSagaResponse response =
        new OrderSagaResponse(
            "ORD-200",
            "COMPENSATED",
            "RELEASE_INVENTORY",
            "cid-200",
            "Payment rejected",
            true,
            OffsetDateTime.parse("2026-12-07T15:00:00Z"),
            OffsetDateTime.parse("2026-12-07T15:00:02Z"));
    when(sagaPersistenceService.findByOrderNumber("ORD-200", ReadPolicy.CRITICAL))
        .thenReturn(new RoutedResult<>(Optional.of(response), DbNode.PRIMARY, 1));

    mvc.perform(get("/api/orders/ORD-200/saga").header("X-Consistency", "critical"))
        .andExpect(status().isOk())
        .andExpect(header().string("X-Database-Node", "PRIMARY"))
        .andExpect(jsonPath("$.status").value("COMPENSATED"))
        .andExpect(jsonPath("$.terminal").value(true))
        .andExpect(jsonPath("$.failureReason").value("Payment rejected"));

    verify(sagaPersistenceService).findByOrderNumber("ORD-200", ReadPolicy.CRITICAL);
  }

  @Test
  void returns404WhenSagaDoesNotExist() throws Exception {
    when(sagaPersistenceService.findByOrderNumber("ORD-404", ReadPolicy.ORDINARY))
        .thenReturn(new RoutedResult<>(Optional.empty(), REPLICA_1, 1));
    when(replicaStatus.lagMs(REPLICA_1)).thenReturn(OptionalLong.empty());

    mvc.perform(get("/api/orders/ORD-404/saga")).andExpect(status().isNotFound());
  }
}
