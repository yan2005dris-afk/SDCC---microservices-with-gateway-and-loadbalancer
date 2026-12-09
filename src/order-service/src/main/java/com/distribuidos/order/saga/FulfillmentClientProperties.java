package com.distribuidos.order.saga;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Cliente gRPC hacia {@code fulfillment-service} (Go, sin registro en Eureka).
 *
 * @param host host del servicio.
 * @param port puerto gRPC.
 * @param deadline deadline explícito por llamada.
 */
@ConfigurationProperties("sdcc.fulfillment.grpc")
public record FulfillmentClientProperties(
    @DefaultValue("fulfillment-service") String host,
    @DefaultValue("9090") int port,
    @DefaultValue("1500ms") Duration deadline) {}
