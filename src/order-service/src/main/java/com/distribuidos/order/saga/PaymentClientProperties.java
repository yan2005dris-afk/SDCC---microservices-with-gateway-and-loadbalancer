package com.distribuidos.order.saga;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Cliente HTTP hacia {@code payment-service} (Python, sin registro en Eureka).
 *
 * <p>Presupuesto: {@code connectTimeout + readTimeout} + escritura debe quedar por debajo del
 * {@code timelimiter} del Gateway; si el Gateway cortara antes, la compensación no se ejecutaría.
 *
 * @param baseUrl URL directa del servicio (no balanceada).
 * @param connectTimeout tiempo máximo para conectar.
 * @param readTimeout tiempo máximo de espera de la respuesta.
 * @param enabled si {@code false} se usa el cliente simulado por defecto.
 */
@ConfigurationProperties("sdcc.payment")
public record PaymentClientProperties(
    @DefaultValue("http://payment-service:8084") String baseUrl,
    @DefaultValue("300ms") Duration connectTimeout,
    @DefaultValue("1200ms") Duration readTimeout,
    @DefaultValue("true") boolean enabled) {}
