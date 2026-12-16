package com.distribuidos.order.monitoring;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.RestClient;

/** Cliente HTTP acotado que usan las comprobaciones de disponibilidad y la lectura de la DLQ. */
@Configuration
public class MonitoringConfig {

  /**
   * Construye el {@link RestClient} con timeouts cortos.
   *
   * @param properties configuración del monitoreo.
   * @return cliente HTTP compartido.
   */
  @Bean
  RestClient monitoringRestClient(MonitoringProperties properties) {
    SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
    factory.setConnectTimeout((int) properties.getHttpConnectTimeout().toMillis());
    factory.setReadTimeout((int) properties.getHttpReadTimeout().toMillis());
    return RestClient.builder().requestFactory(factory).build();
  }
}
