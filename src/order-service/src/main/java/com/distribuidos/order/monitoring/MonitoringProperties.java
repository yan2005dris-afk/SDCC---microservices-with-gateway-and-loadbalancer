package com.distribuidos.order.monitoring;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/** Configuración del monitoreo y del stream SSE de transiciones. */
@Component
@ConfigurationProperties(prefix = "sdcc.monitoring")
public class MonitoringProperties {

  /** Timeout de conexión de las comprobaciones HTTP. */
  private Duration httpConnectTimeout = Duration.ofMillis(500);

  /** Timeout de lectura de las comprobaciones HTTP. */
  private Duration httpReadTimeout = Duration.ofSeconds(1);

  /** Puerto interno de la API de management de RabbitMQ. */
  private int rabbitManagementPort = 15672;

  /** Puerto HTTP de salud del fulfillment-service (Go). */
  private int fulfillmentHealthPort = 9091;

  /** Intervalo del poller que lee transiciones nuevas de la BD. */
  private long streamPollIntervalMs = 1000;

  /** Intervalo del heartbeat que mantiene viva la conexión SSE. */
  private long streamHeartbeatIntervalMs = 15000;

  /** Máximo de eventos que se reproducen al reconectar. */
  private int streamReplayLimit = 200;

  public Duration getHttpConnectTimeout() {
    return httpConnectTimeout;
  }

  public void setHttpConnectTimeout(Duration httpConnectTimeout) {
    this.httpConnectTimeout = httpConnectTimeout;
  }

  public Duration getHttpReadTimeout() {
    return httpReadTimeout;
  }

  public void setHttpReadTimeout(Duration httpReadTimeout) {
    this.httpReadTimeout = httpReadTimeout;
  }

  public int getRabbitManagementPort() {
    return rabbitManagementPort;
  }

  public void setRabbitManagementPort(int rabbitManagementPort) {
    this.rabbitManagementPort = rabbitManagementPort;
  }

  public int getFulfillmentHealthPort() {
    return fulfillmentHealthPort;
  }

  public void setFulfillmentHealthPort(int fulfillmentHealthPort) {
    this.fulfillmentHealthPort = fulfillmentHealthPort;
  }

  public long getStreamPollIntervalMs() {
    return streamPollIntervalMs;
  }

  public void setStreamPollIntervalMs(long streamPollIntervalMs) {
    this.streamPollIntervalMs = streamPollIntervalMs;
  }

  public long getStreamHeartbeatIntervalMs() {
    return streamHeartbeatIntervalMs;
  }

  public void setStreamHeartbeatIntervalMs(long streamHeartbeatIntervalMs) {
    this.streamHeartbeatIntervalMs = streamHeartbeatIntervalMs;
  }

  public int getStreamReplayLimit() {
    return streamReplayLimit;
  }

  public void setStreamReplayLimit(int streamReplayLimit) {
    this.streamReplayLimit = streamReplayLimit;
  }
}
