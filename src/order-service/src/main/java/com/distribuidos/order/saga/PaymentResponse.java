package com.distribuidos.order.saga;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Respuesta de {@code payment-service}. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record PaymentResponse(
    String paymentId,
    String orderNumber,
    String status,
    String reason,
    String correlationId,
    String processedAt) {}
