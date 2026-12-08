package com.distribuidos.order.saga;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.RestClient;

/**
 * {@link RestClient} hacia {@code payment-service}: directo (sin LoadBalancer, porque Python no se
 * registra en Eureka), con timeouts y correlación.
 */
@Configuration
@EnableConfigurationProperties(PaymentClientProperties.class)
public class PaymentClientConfig {

  @Bean
  @ConditionalOnProperty(name = "sdcc.payment.enabled", havingValue = "true", matchIfMissing = true)
  public PaymentStepClient restPaymentStepClient(
      PaymentClientProperties properties, ObjectMapper objectMapper) {
    SimpleClientHttpRequestFactory requestFactory = new SimpleClientHttpRequestFactory();
    requestFactory.setConnectTimeout(properties.connectTimeout());
    requestFactory.setReadTimeout(properties.readTimeout());
    RestClient restClient =
        RestClient.builder()
            .baseUrl(properties.baseUrl())
            .requestFactory(requestFactory)
            .build();
    return new RestPaymentStepClient(restClient, objectMapper);
  }
}
