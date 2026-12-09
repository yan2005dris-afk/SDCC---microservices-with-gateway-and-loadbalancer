package com.distribuidos.order.messaging;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

@Component
@ConfigurationProperties("sdcc.messaging.retry")
public class RetryProperties {

  private int maxRetries = 3;
  private String exchange = "sdcc.orders.retry";

  public int getMaxRetries() {
    return maxRetries;
  }

  public void setMaxRetries(int maxRetries) {
    if (maxRetries < 0) {
      throw new IllegalArgumentException("maxRetries must be nonnegative");
    }
    this.maxRetries = maxRetries;
  }

  public String getExchange() {
    return exchange;
  }

  public void setExchange(String exchange) {
    this.exchange = exchange;
  }
}
