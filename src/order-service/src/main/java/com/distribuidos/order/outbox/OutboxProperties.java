package com.distribuidos.order.outbox;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;
import org.springframework.validation.annotation.Validated;

/** Propiedades operativas del publicador transaccional Outbox. */
@Component
@ConfigurationProperties(prefix = "sdcc.outbox")
@Validated
public class OutboxProperties {

  private boolean enabled = true;
  private Duration pollInterval = Duration.ofSeconds(1);
  private Duration confirmTimeout = Duration.ofSeconds(5);
  private int batchSize = 50;
  private String exchange = "sdcc.orders.events";

  public boolean isEnabled() {
    return enabled;
  }

  public void setEnabled(boolean enabled) {
    this.enabled = enabled;
  }

  public Duration getPollInterval() {
    return pollInterval;
  }

  public void setPollInterval(Duration pollInterval) {
    this.pollInterval = pollInterval;
  }

  public Duration getConfirmTimeout() {
    return confirmTimeout;
  }

  public void setConfirmTimeout(Duration confirmTimeout) {
    this.confirmTimeout = confirmTimeout;
  }

  public int getBatchSize() {
    return batchSize;
  }

  public void setBatchSize(int batchSize) {
    this.batchSize = batchSize;
  }

  public String getExchange() {
    return exchange;
  }

  public void setExchange(String exchange) {
    this.exchange = exchange;
  }
}
