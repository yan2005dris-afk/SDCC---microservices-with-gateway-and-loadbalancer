package com.distribuidos.order.saga;

import com.distribuidos.fulfillment.proto.v1.FulfillmentItem;
import com.distribuidos.fulfillment.proto.v1.FulfillmentServiceGrpc;
import com.distribuidos.fulfillment.proto.v1.GetPreparationStatusRequest;
import com.distribuidos.fulfillment.proto.v1.PreparationStatus;
import com.distribuidos.fulfillment.proto.v1.PrepareOrderRequest;
import com.distribuidos.fulfillment.proto.v1.PrepareOrderResponse;
import com.distribuidos.order.model.OrderItem;
import io.grpc.Metadata;
import io.grpc.Status;
import io.grpc.StatusRuntimeException;
import io.grpc.stub.MetadataUtils;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * Adaptador gRPC real hacia {@code fulfillment-service}.
 *
 * <p>Cada llamada lleva deadline explícito y {@code x-correlation-id}. Un error de transporte se
 * traduce a {@link FulfillmentUnavailableException}; nunca se devuelve {@code READY} ante error.
 */
public class GrpcFulfillmentStepClient implements FulfillmentStepClient {

  private static final Logger log = LoggerFactory.getLogger(GrpcFulfillmentStepClient.class);
  private static final Metadata.Key<String> CORRELATION_ID =
      Metadata.Key.of("x-correlation-id", Metadata.ASCII_STRING_MARSHALLER);

  private final FulfillmentServiceGrpc.FulfillmentServiceBlockingStub stub;
  private final Duration deadline;

  public GrpcFulfillmentStepClient(
      FulfillmentServiceGrpc.FulfillmentServiceBlockingStub stub, Duration deadline) {
    this.stub = stub;
    this.deadline = deadline;
  }

  @Override
  public FulfillmentResult prepare(
      String orderNumber, List<OrderItem> items, String correlationId) {
    PrepareOrderRequest request =
        PrepareOrderRequest.newBuilder()
            .setOrderNumber(orderNumber)
            .setCorrelationId(correlationId)
            .addAllItems(items.stream().map(GrpcFulfillmentStepClient::toItem).toList())
            .build();

    Metadata metadata = new Metadata();
    metadata.put(CORRELATION_ID, correlationId);

    long start = System.nanoTime();
    try {
      PrepareOrderResponse response =
          stub.withInterceptors(MetadataUtils.newAttachHeadersInterceptor(metadata))
              .withDeadlineAfter(deadline.toMillis(), TimeUnit.MILLISECONDS)
              .prepareOrder(request);
      String status = mapStatus(response.getStatus());
      log.info(
          "grpc.prepare orderNumber={} fulfillmentId={} status={} elapsedMs={} cid={}",
          orderNumber,
          response.getFulfillmentId(),
          status,
          elapsedMs(start),
          correlationId);
      return new FulfillmentResult(response.getFulfillmentId(), status);
    } catch (StatusRuntimeException ex) {
      Status.Code code = ex.getStatus().getCode();
      log.warn(
          "grpc.prepare_failed orderNumber={} code={} elapsedMs={} cid={}",
          orderNumber,
          code,
          elapsedMs(start),
          correlationId);
      if (code == Status.Code.INVALID_ARGUMENT) {
        throw new IllegalArgumentException(
            "fulfillment rejected: " + ex.getStatus().getDescription(), ex);
      }
      if (code == Status.Code.UNAVAILABLE || code == Status.Code.DEADLINE_EXCEEDED) {
        return reconcile(orderNumber, correlationId, metadata, ex, start);
      }
      throw new FulfillmentUnavailableException("fulfillment call failed: " + code, ex);
    }
  }

  private FulfillmentResult reconcile(
      String orderNumber,
      String correlationId,
      Metadata metadata,
      StatusRuntimeException originalFailure,
      long start) {
    try {
      PrepareOrderResponse response =
          stub.withInterceptors(MetadataUtils.newAttachHeadersInterceptor(metadata))
              .withDeadlineAfter(deadline.toMillis(), TimeUnit.MILLISECONDS)
              .getPreparationStatus(
                  GetPreparationStatusRequest.newBuilder()
                      .setOrderNumber(orderNumber)
                      .setCorrelationId(correlationId)
                      .build());
      if (response.getStatus() == PreparationStatus.PREPARATION_STATUS_READY) {
        log.info(
            "grpc.reconciled_ready orderNumber={} fulfillmentId={} elapsedMs={} cid={}",
            orderNumber,
            response.getFulfillmentId(),
            elapsedMs(start),
            correlationId);
        return new FulfillmentResult(response.getFulfillmentId(), "READY");
      }
      log.warn(
          "grpc.reconciliation_not_ready orderNumber={} status={} cid={}",
          orderNumber,
          mapStatus(response.getStatus()),
          correlationId);
    } catch (StatusRuntimeException statusFailure) {
      log.warn(
          "grpc.reconciliation_failed orderNumber={} code={} cid={}",
          orderNumber,
          statusFailure.getStatus().getCode(),
          correlationId);
    }
    throw new FulfillmentUnavailableException(
        "fulfillment result is not confirmed READY after " + originalFailure.getStatus().getCode(),
        originalFailure);
  }

  private static long elapsedMs(long startNanos) {
    return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startNanos);
  }

  private static String mapStatus(PreparationStatus status) {
    if (status == PreparationStatus.PREPARATION_STATUS_READY) {
      return "READY";
    }
    if (status == PreparationStatus.PREPARATION_STATUS_FAILED) {
      return "FAILED";
    }
    return status.name();
  }

  private static FulfillmentItem toItem(OrderItem item) {
    return FulfillmentItem.newBuilder()
        .setProductCode(item.getProductCode())
        .setProductName(item.getProductName())
        .setQuantity(item.getQuantity())
        .build();
  }
}
