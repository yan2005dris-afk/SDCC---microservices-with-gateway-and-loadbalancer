package com.distribuidos.order.model;

import com.distribuidos.order.saga.SagaStatus;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;

/** Estado persistido de la Saga de un pedido en {@code orders_db}. */
@Entity
@Table(name = "order_sagas")
public class OrderSaga {

  @Id
  @GeneratedValue(strategy = GenerationType.IDENTITY)
  private Long id;

  @Column(name = "order_number", unique = true, nullable = false, length = 64)
  private String orderNumber;

  @Enumerated(EnumType.STRING)
  @Column(nullable = false, length = 40)
  private SagaStatus status;

  @Column(name = "current_step", nullable = false, length = 64)
  private String currentStep;

  @Column(name = "correlation_id", nullable = false, length = 128)
  private String correlationId;

  @Column(name = "failure_reason", columnDefinition = "TEXT")
  private String failureReason;

  @Version
  @Column(nullable = false)
  private Long version = 0L;

  @Column(name = "created_at", nullable = false, updatable = false)
  private OffsetDateTime createdAt = OffsetDateTime.now(ZoneOffset.UTC);

  @Column(name = "updated_at", nullable = false)
  private OffsetDateTime updatedAt = OffsetDateTime.now(ZoneOffset.UTC);

  public OrderSaga() {}

  public Long getId() {
    return id;
  }

  public String getOrderNumber() {
    return orderNumber;
  }

  public void setOrderNumber(String orderNumber) {
    this.orderNumber = orderNumber;
  }

  public SagaStatus getStatus() {
    return status;
  }

  public void setStatus(SagaStatus status) {
    this.status = status;
  }

  public String getCurrentStep() {
    return currentStep;
  }

  public void setCurrentStep(String currentStep) {
    this.currentStep = currentStep;
  }

  public String getCorrelationId() {
    return correlationId;
  }

  public void setCorrelationId(String correlationId) {
    this.correlationId = correlationId;
  }

  public String getFailureReason() {
    return failureReason;
  }

  public void setFailureReason(String failureReason) {
    this.failureReason = failureReason;
  }

  public Long getVersion() {
    return version;
  }

  public OffsetDateTime getCreatedAt() {
    return createdAt;
  }

  public OffsetDateTime getUpdatedAt() {
    return updatedAt;
  }

  public void setUpdatedAt(OffsetDateTime updatedAt) {
    this.updatedAt = updatedAt;
  }
}
