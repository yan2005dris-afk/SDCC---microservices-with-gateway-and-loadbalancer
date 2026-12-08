package com.distribuidos.order.saga;

import com.distribuidos.order.observability.MdcKeys;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.math.BigDecimal;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

/**
 * Adaptador REST real hacia {@code payment-service}.
 *
 * <p>Traduce la respuesta al contrato de la Saga: {@code 200 AUTHORIZED} → autorizado;
 * {@code 402/422} → {@code REJECTED} (el orquestador compensa); timeout/5xx → {@link
 * PaymentUnavailableException} (el orquestador compensa y responde error).
 */
public class RestPaymentStepClient implements PaymentStepClient {

  private static final Logger log = LoggerFactory.getLogger(RestPaymentStepClient.class);
  private static final String IDEMPOTENCY_HEADER = "Idempotency-Key";

  private final RestClient restClient;
  private final ObjectMapper objectMapper;

  public RestPaymentStepClient(RestClient restClient, ObjectMapper objectMapper) {
    this.restClient = restClient;
    this.objectMapper = objectMapper;
  }

  @Override
  public PaymentResult authorize(
      String orderNumber, String customerEmail, BigDecimal amount, String correlationId) {
    PaymentRequest body = new PaymentRequest(orderNumber, customerEmail, amount, "USD");
    try {
      PaymentResponse response =
          restClient
              .post()
              .uri("/api/payments")
              .header(MdcKeys.CORRELATION_ID_HEADER, correlationId)
              .header(IDEMPOTENCY_HEADER, orderNumber)
              .contentType(MediaType.APPLICATION_JSON)
              .body(body)
              .retrieve()
              .body(PaymentResponse.class);
      if (response == null) {
        throw new PaymentUnavailableException("payment-service returned an empty body", null);
      }
      log.info(
          "payment.response orderNumber={} paymentId={} status={} cid={}",
          orderNumber,
          response.paymentId(),
          response.status(),
          correlationId);
      return new PaymentResult(response.paymentId(), response.status());
    } catch (RestClientResponseException ex) {
      HttpStatus status = HttpStatus.resolve(ex.getStatusCode().value());
      if (status == HttpStatus.PAYMENT_REQUIRED || status == HttpStatus.UNPROCESSABLE_ENTITY) {
        PaymentResponse rejected = parse(ex.getResponseBodyAsString());
        String paymentId = rejected == null ? null : rejected.paymentId();
        log.info(
            "payment.rejected orderNumber={} paymentId={} httpStatus={} cid={}",
            orderNumber,
            paymentId,
            ex.getStatusCode().value(),
            correlationId);
        return new PaymentResult(paymentId, "REJECTED");
      }
      throw new PaymentUnavailableException(
          "payment-service error status=" + ex.getStatusCode().value(), ex);
    } catch (ResourceAccessException ex) {
      throw new PaymentUnavailableException("payment-service unreachable or timed out", ex);
    }
  }

  private PaymentResponse parse(String body) {
    try {
      return objectMapper.readValue(body, PaymentResponse.class);
    } catch (Exception ignored) {
      return null;
    }
  }
}
