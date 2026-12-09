package com.distribuidos.order.saga;

import com.distribuidos.fulfillment.proto.v1.FulfillmentServiceGrpc;
import io.grpc.ManagedChannel;
import io.grpc.ManagedChannelBuilder;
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

  /**
   * Crea el canal gRPC directo y en texto plano hacia fulfillment-service.
   *
   * @param properties configuración del host y puerto
   * @return canal gRPC administrado
   */
  @Bean(destroyMethod = "shutdownNow")
  public ManagedChannel fulfillmentChannel(FulfillmentClientProperties properties) {
    return ManagedChannelBuilder.forAddress(properties.host(), properties.port())
        .usePlaintext()
        .build();
  }

  /**
   * Crea la implementación gRPC real del paso de fulfillment de la Saga.
   *
   * @param fulfillmentChannel canal gRPC administrado
   * @param properties configuración del deadline
   * @return cliente real de fulfillment
   */
  @Bean
  public FulfillmentStepClient fulfillmentGrpcStepClient(
      ManagedChannel fulfillmentChannel, FulfillmentClientProperties properties) {
    return new GrpcFulfillmentStepClient(
        FulfillmentServiceGrpc.newBlockingStub(fulfillmentChannel), properties.deadline());
  }
}
