package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.distribuidos.fulfillment.proto.v1.FulfillmentServiceGrpc;
import com.distribuidos.fulfillment.proto.v1.GetPreparationStatusRequest;
import com.distribuidos.fulfillment.proto.v1.PreparationStatus;
import com.distribuidos.fulfillment.proto.v1.PrepareOrderRequest;
import com.distribuidos.fulfillment.proto.v1.PrepareOrderResponse;
import com.distribuidos.order.model.OrderItem;
import io.grpc.ManagedChannel;
import io.grpc.Metadata;
import io.grpc.Server;
import io.grpc.ServerCall;
import io.grpc.ServerCallHandler;
import io.grpc.ServerInterceptor;
import io.grpc.ServerInterceptors;
import io.grpc.Status;
import io.grpc.inprocess.InProcessChannelBuilder;
import io.grpc.inprocess.InProcessServerBuilder;
import io.grpc.stub.StreamObserver;
import java.io.IOException;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class FulfillmentGrpcStepClientTest {

  private static final Duration DEADLINE = Duration.ofMillis(500);

  private final AtomicReference<Metadata> capturedHeaders = new AtomicReference<>();
  private volatile PreparationStatus responseStatus = PreparationStatus.PREPARATION_STATUS_READY;
  private volatile PreparationStatus reconciledStatus = PreparationStatus.PREPARATION_STATUS_READY;
  private volatile Status.Code prepareErrorCode;
  private volatile Status.Code statusErrorCode = Status.Code.NOT_FOUND;
  private volatile boolean invalidArgument;
  private volatile long delayMs;

  private Server server;
  private ManagedChannel channel;

  @BeforeEach
  void setUp() throws IOException {
    String name = InProcessServerBuilder.generateName();
    server =
        InProcessServerBuilder.forName(name)
            .addService(ServerInterceptors.intercept(new FakeFulfillment(), captureHeaders()))
            .build()
            .start();
    channel = InProcessChannelBuilder.forName(name).build();
  }

  @AfterEach
  void tearDown() throws InterruptedException {
    channel.shutdownNow().awaitTermination(5, TimeUnit.SECONDS);
    server.shutdownNow().awaitTermination(5, TimeUnit.SECONDS);
  }

  private GrpcFulfillmentStepClient client(Duration deadline) {
    return new GrpcFulfillmentStepClient(FulfillmentServiceGrpc.newBlockingStub(channel), deadline);
  }

  private List<OrderItem> items() {
    OrderItem item = new OrderItem();
    item.setProductCode("PROD-001");
    item.setProductName("Laptop");
    item.setQuantity(2);
    return List.of(item);
  }

  @Test
  void readyResponseIsMappedAndCorrelationIsSent() {
    FulfillmentStepClient.FulfillmentResult result =
        client(DEADLINE).prepare("ORD-1", items(), "cid-1");

    assertThat(result.status()).isEqualTo("READY");
    assertThat(result.fulfillmentId()).isEqualTo("ful-ORD-1");
    Metadata.Key<String> key =
        Metadata.Key.of("x-correlation-id", Metadata.ASCII_STRING_MARSHALLER);
    assertThat(capturedHeaders.get().get(key)).isEqualTo("cid-1");
  }

  @Test
  void failedStatusIsMapped() {
    responseStatus = PreparationStatus.PREPARATION_STATUS_FAILED;

    assertThat(client(DEADLINE).prepare("ORD-2", items(), "cid-2").status()).isEqualTo("FAILED");
  }

  @Test
  void unspecifiedStatusIsNotReady() {
    responseStatus = PreparationStatus.PREPARATION_STATUS_UNSPECIFIED;

    assertThat(client(DEADLINE).prepare("ORD-UNSPECIFIED", items(), "cid-unspecified").status())
        .isNotEqualTo("READY");
  }

  @Test
  void pendingStatusIsNotReady() {
    responseStatus = PreparationStatus.PREPARATION_STATUS_PENDING;

    assertThat(client(DEADLINE).prepare("ORD-PENDING", items(), "cid-pending").status())
        .isNotEqualTo("READY");
  }

  @Test
  void deadlineExceededReconcilesToReady() {
    prepareErrorCode = Status.Code.DEADLINE_EXCEEDED;
    statusErrorCode = null;
    reconciledStatus = PreparationStatus.PREPARATION_STATUS_READY;

    FulfillmentStepClient.FulfillmentResult result =
        client(DEADLINE).prepare("ORD-DEADLINE-READY", items(), "cid-deadline");

    assertThat(result.status()).isEqualTo("READY");
    assertThat(result.fulfillmentId()).isEqualTo("ful-ORD-DEADLINE-READY");
    Metadata.Key<String> key =
        Metadata.Key.of("x-correlation-id", Metadata.ASCII_STRING_MARSHALLER);
    assertThat(capturedHeaders.get().get(key)).isEqualTo("cid-deadline");
  }

  @Test
  void unavailableReconcilesToReady() {
    prepareErrorCode = Status.Code.UNAVAILABLE;
    statusErrorCode = null;
    reconciledStatus = PreparationStatus.PREPARATION_STATUS_READY;

    FulfillmentStepClient.FulfillmentResult result =
        client(DEADLINE).prepare("ORD-UNAVAILABLE-READY", items(), "cid-unavailable");

    assertThat(result.status()).isEqualTo("READY");
    assertThat(result.fulfillmentId()).isEqualTo("ful-ORD-UNAVAILABLE-READY");
  }

  @Test
  void deadlineExceededWithoutReadyStatusIsRejected() {
    prepareErrorCode = Status.Code.DEADLINE_EXCEEDED;

    assertThatThrownBy(() -> client(DEADLINE).prepare("ORD-NOT-FOUND", items(), "cid-not-found"))
        .isInstanceOf(FulfillmentUnavailableException.class);
  }

  @Test
  void invalidArgumentIsRejected() {
    invalidArgument = true;

    assertThatThrownBy(() -> client(DEADLINE).prepare("ORD-3", items(), "cid-3"))
        .isInstanceOf(IllegalArgumentException.class);
  }

  @Test
  void unavailableServerThrowsDomainException() throws InterruptedException {
    server.shutdownNow().awaitTermination(5, TimeUnit.SECONDS);

    assertThatThrownBy(() -> client(DEADLINE).prepare("ORD-4", items(), "cid-4"))
        .isInstanceOf(FulfillmentUnavailableException.class);
  }

  @Test
  void deadlineExceededWithoutRowThrowsDomainException() {
    delayMs = 1000;

    assertThatThrownBy(() -> client(Duration.ofMillis(50)).prepare("ORD-5", items(), "cid-5"))
        .isInstanceOf(FulfillmentUnavailableException.class);
  }

  private ServerInterceptor captureHeaders() {
    return new ServerInterceptor() {
      @Override
      public <ReqT, RespT> ServerCall.Listener<ReqT> interceptCall(
          ServerCall<ReqT, RespT> call, Metadata headers, ServerCallHandler<ReqT, RespT> next) {
        capturedHeaders.set(headers);
        return next.startCall(call, headers);
      }
    };
  }

  private final class FakeFulfillment
      extends com.distribuidos.fulfillment.proto.v1.FulfillmentServiceGrpc
          .FulfillmentServiceImplBase {

    @Override
    public void prepareOrder(
        PrepareOrderRequest request, StreamObserver<PrepareOrderResponse> observer) {
      if (prepareErrorCode != null) {
        observer.onError(Status.fromCode(prepareErrorCode).asRuntimeException());
        return;
      }
      if (delayMs > 0) {
        try {
          Thread.sleep(delayMs);
        } catch (InterruptedException ex) {
          Thread.currentThread().interrupt();
        }
      }
      if (invalidArgument) {
        observer.onError(Status.INVALID_ARGUMENT.withDescription("bad input").asRuntimeException());
        return;
      }
      observer.onNext(
          PrepareOrderResponse.newBuilder()
              .setFulfillmentId("ful-" + request.getOrderNumber())
              .setOrderNumber(request.getOrderNumber())
              .setStatus(responseStatus)
              .build());
      observer.onCompleted();
    }

    @Override
    public void getPreparationStatus(
        GetPreparationStatusRequest request, StreamObserver<PrepareOrderResponse> observer) {
      if (statusErrorCode != null) {
        observer.onError(Status.fromCode(statusErrorCode).asRuntimeException());
        return;
      }
      observer.onNext(
          PrepareOrderResponse.newBuilder()
              .setFulfillmentId("ful-" + request.getOrderNumber())
              .setOrderNumber(request.getOrderNumber())
              .setStatus(reconciledStatus)
              .build());
      observer.onCompleted();
    }
  }
}
