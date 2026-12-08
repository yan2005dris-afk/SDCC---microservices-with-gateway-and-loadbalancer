package com.distribuidos.order.fulfillment;

import static org.assertj.core.api.Assertions.assertThat;

import com.distribuidos.fulfillment.proto.v1.FulfillmentServiceGrpc;
import com.distribuidos.fulfillment.proto.v1.PreparationStatus;
import com.distribuidos.fulfillment.proto.v1.PrepareOrderRequest;
import org.junit.jupiter.api.Test;

/** Guards that protobuf/gRPC stubs are generated from src/proto/fulfillment.proto. */
class FulfillmentStubGenerationTest {

  @Test
  void stubsAreGeneratedFromProto() {
    PrepareOrderRequest request = PrepareOrderRequest.newBuilder().setOrderNumber("ORD-1").build();

    assertThat(request.getOrderNumber()).isEqualTo("ORD-1");
    assertThat(PreparationStatus.PREPARATION_STATUS_READY.getNumber()).isEqualTo(2);
    assertThat(FulfillmentServiceGrpc.SERVICE_NAME)
        .isEqualTo("sdcc.fulfillment.v1.FulfillmentService");
  }
}
