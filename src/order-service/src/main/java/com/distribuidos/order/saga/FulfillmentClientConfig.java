package com.distribuidos.order.saga;

import com.distribuidos.fulfillment.proto.v1.FulfillmentServiceGrpc;
import io.grpc.ManagedChannel;
import io.grpc.ManagedChannelBuilder;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Canal y cliente gRPC hacia {@code fulfillment-service}: directo (Go no se registra en Eureka),
 * texto plano y con deadline por llamada.
 */
@Configuration
@EnableConfigurationProperties(FulfillmentClientProperties.class)
public class FulfillmentClientConfig {

  @Bean(destroyMethod = "shutdownNow")
  @ConditionalOnProperty(
      name = "sdcc.fulfillment.enabled",
      havingValue = "true",
      matchIfMissing = true)
  public ManagedChannel fulfillmentChannel(FulfillmentClientProperties properties) {
    return ManagedChannelBuilder.forAddress(properties.host(), properties.port())
        .usePlaintext()
        .build();
  }

  @Bean
  @ConditionalOnProperty(
      name = "sdcc.fulfillment.enabled",
      havingValue = "true",
      matchIfMissing = true)
  public FulfillmentStepClient fulfillmentGrpcStepClient(
      ManagedChannel fulfillmentChannel, FulfillmentClientProperties properties) {
    return new FulfillmentGrpcStepClient(
        FulfillmentServiceGrpc.newBlockingStub(fulfillmentChannel), properties.deadline());
  }
}
