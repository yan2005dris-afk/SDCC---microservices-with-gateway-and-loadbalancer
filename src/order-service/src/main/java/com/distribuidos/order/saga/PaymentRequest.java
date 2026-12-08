package com.distribuidos.order.saga;

import java.math.BigDecimal;

/** Cuerpo de {@code POST /api/payments}. */
public record PaymentRequest(
    String orderNumber, String customerEmail, BigDecimal amount, String currency) {}
