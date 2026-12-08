package com.distribuidos.order.saga;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.header;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.math.BigDecimal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

class RestPaymentStepClientTest {

  private static final String BASE = "http://payment-service:8084";

  private MockRestServiceServer server;
  private RestPaymentStepClient client;

  @BeforeEach
  void setUp() {
    RestClient.Builder builder = RestClient.builder().baseUrl(BASE);
    server = MockRestServiceServer.bindTo(builder).build();
    client = new RestPaymentStepClient(builder.build(), new ObjectMapper());
  }

  @Test
  void authorizedOn200() {
    server
        .expect(requestTo(BASE + "/api/payments"))
        .andExpect(method(HttpMethod.POST))
        .andExpect(header("Idempotency-Key", "ORD-1"))
        .andExpect(header("X-Correlation-Id", "cid-1"))
        .andRespond(
            withSuccess(
                "{\"paymentId\":\"pay-1\",\"orderNumber\":\"ORD-1\",\"status\":\"AUTHORIZED\"}",
                MediaType.APPLICATION_JSON));

    PaymentStepClient.PaymentResult result =
        client.authorize("ORD-1", "a@b.invalid", new BigDecimal("10.00"), "cid-1");

    assertEquals("pay-1", result.paymentId());
    assertEquals("AUTHORIZED", result.status());
    server.verify();
  }

  @Test
  void rejectedOn402() {
    server
        .expect(requestTo(BASE + "/api/payments"))
        .andRespond(
            withStatus(HttpStatus.PAYMENT_REQUIRED)
                .contentType(MediaType.APPLICATION_JSON)
                .body(
                    "{\"paymentId\":\"pay-2\",\"orderNumber\":\"ORD-2\",\"status\":\"REJECTED\",\"reason\":\"SIMULATED_REJECT\"}"));

    PaymentStepClient.PaymentResult result =
        client.authorize("ORD-2", "a@b.invalid", new BigDecimal("10.00"), "cid-2");

    assertEquals("pay-2", result.paymentId());
    assertEquals("REJECTED", result.status());
  }

  @Test
  void unavailableOn500() {
    server
        .expect(requestTo(BASE + "/api/payments"))
        .andRespond(withStatus(HttpStatus.INTERNAL_SERVER_ERROR));

    assertThrows(
        PaymentUnavailableException.class,
        () -> client.authorize("ORD-3", "a@b.invalid", new BigDecimal("10.00"), "cid-3"));
  }

  @Test
  void unavailableOnTimeout() {
    server
        .expect(requestTo(BASE + "/api/payments"))
        .andRespond(
            request -> {
              throw new java.net.SocketTimeoutException("read timed out");
            });

    assertThrows(
        PaymentUnavailableException.class,
        () -> client.authorize("ORD-4", "a@b.invalid", new BigDecimal("10.00"), "cid-4"));
  }
}
