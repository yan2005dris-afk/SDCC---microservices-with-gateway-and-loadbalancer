package com.distribuidos.order.monitoring;

import com.fasterxml.jackson.databind.JsonNode;
import com.netflix.appinfo.InstanceInfo;
import com.netflix.discovery.EurekaClient;
import com.netflix.discovery.shared.Application;
import com.netflix.discovery.shared.Applications;
import jakarta.annotation.PreDestroy;
import java.net.URI;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.function.Supplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

/**
 * Comprueba la disponibilidad real de los servicios Java, Python, Go y de RabbitMQ.
 *
 * <p>Cada comprobación es independiente y tiene timeout propio: una dependencia caída se reporta
 * como {@code DOWN} sin impedir que el resto del snapshot se genere.
 */
@Service
public class AvailabilityService {

  private static final Logger log = LoggerFactory.getLogger(AvailabilityService.class);

  static final String UP = "UP";
  static final String DOWN = "DOWN";
  static final String UNKNOWN = "UNKNOWN";

  static final String KIND_JAVA = "JAVA";
  static final String KIND_PYTHON = "PYTHON";
  static final String KIND_GO = "GO";
  static final String KIND_BROKER = "BROKER";

  private static final String DLQ_QUEUE = "orders.dlq";

  private final RestClient restClient;
  private final ObjectProvider<EurekaClient> eurekaClientProvider;
  private final ExecutorService executor =
      Executors.newFixedThreadPool(
          4,
          runnable -> {
            Thread thread = new Thread(runnable, "monitoring-check");
            thread.setDaemon(true);
            return thread;
          });

  private final String eurekaDefaultZone;
  private final String paymentBaseUrl;
  private final String fulfillmentHost;
  private final String rabbitHost;
  private final String rabbitUser;
  private final String rabbitPassword;
  private final String rabbitVhost;
  private final MonitoringProperties properties;

  /**
   * Crea el servicio de disponibilidad.
   *
   * @param restClient cliente HTTP acotado.
   * @param eurekaClientProvider proveedor opcional del registro Eureka (ausente si Eureka está
   *     deshabilitado en tests).
   * @param eurekaDefaultZone URL del servidor Eureka.
   * @param paymentBaseUrl URL base de payment-service.
   * @param fulfillmentHost host de fulfillment-service.
   * @param rabbitHost host de RabbitMQ.
   * @param rabbitUser usuario de RabbitMQ.
   * @param rabbitPassword contraseña de RabbitMQ.
   * @param rabbitVhost vhost de RabbitMQ.
   * @param properties configuración del monitoreo.
   */
  public AvailabilityService(
      @Qualifier("monitoringRestClient") RestClient restClient,
      ObjectProvider<EurekaClient> eurekaClientProvider,
      @Value("${eureka.client.service-url.defaultZone:http://localhost:8761/eureka/}")
          String eurekaDefaultZone,
      @Value("${sdcc.payment.base-url:http://payment-service:8084}") String paymentBaseUrl,
      @Value("${sdcc.fulfillment.grpc.host:fulfillment-service}") String fulfillmentHost,
      @Value("${spring.rabbitmq.host:localhost}") String rabbitHost,
      @Value("${spring.rabbitmq.username:guest}") String rabbitUser,
      @Value("${spring.rabbitmq.password:}") String rabbitPassword,
      @Value("${spring.rabbitmq.virtual-host:/}") String rabbitVhost,
      MonitoringProperties properties) {
    this.restClient = restClient;
    this.eurekaClientProvider = eurekaClientProvider;
    this.eurekaDefaultZone = eurekaDefaultZone;
    this.paymentBaseUrl = paymentBaseUrl;
    this.fulfillmentHost = fulfillmentHost;
    this.rabbitHost = rabbitHost;
    this.rabbitUser = rabbitUser;
    this.rabbitPassword = rabbitPassword;
    this.rabbitVhost = rabbitVhost;
    this.properties = properties;
  }

  @PreDestroy
  void shutdown() {
    executor.shutdownNow();
  }

  /**
   * Resultado de una ronda de comprobaciones.
   *
   * @param services disponibilidad por servicio o instancia.
   * @param queues profundidad de cada cola.
   * @param queueTotals totales de pendientes y DLQ.
   */
  public record AvailabilityResult(
      List<MonitoringSnapshot.ServiceStatus> services,
      List<MonitoringSnapshot.QueueStatus> queues,
      MonitoringSnapshot.QueueTotals queueTotals) {}

  /**
   * Ejecuta todas las comprobaciones en paralelo.
   *
   * @return disponibilidad, colas y totales.
   */
  public AvailabilityResult checkAll() {
    CompletableFuture<List<MonitoringSnapshot.ServiceStatus>> javaCheck =
        async(this::checkJava, List.of(down(KIND_JAVA, "eureka", "timeout de comprobación")));
    CompletableFuture<MonitoringSnapshot.ServiceStatus> paymentCheck =
        async(this::checkPayment, down(KIND_PYTHON, "payment-service", "timeout"));
    CompletableFuture<MonitoringSnapshot.ServiceStatus> goCheck =
        async(this::checkFulfillment, down(KIND_GO, "fulfillment-service", "timeout"));
    CompletableFuture<RabbitCheck> rabbitCheck =
        async(this::checkRabbit, new RabbitCheck(down(KIND_BROKER, "rabbitmq", "timeout")));

    List<MonitoringSnapshot.ServiceStatus> services = new ArrayList<>(javaCheck.join());
    services.add(paymentCheck.join());
    services.add(goCheck.join());
    RabbitCheck rabbit = rabbitCheck.join();
    services.add(rabbit.status());

    return new AvailabilityResult(services, rabbit.queues(), rabbit.totals());
  }

  private <T> CompletableFuture<T> async(Supplier<T> supplier, T fallback) {
    return CompletableFuture.supplyAsync(supplier, executor)
        .orTimeout(2, TimeUnit.SECONDS)
        .exceptionally(
            ex -> {
              log.warn("monitoring.check failed: {}", ex.toString());
              return fallback;
            });
  }

  private List<MonitoringSnapshot.ServiceStatus> checkJava() {
    List<MonitoringSnapshot.ServiceStatus> services = new ArrayList<>();
    EurekaClient eurekaClient = eurekaClientProvider.getIfAvailable();
    if (eurekaClient != null) {
      try {
        Applications applications = eurekaClient.getApplications();
        for (Application application : applications.getRegisteredApplications()) {
          for (InstanceInfo instance : application.getInstances()) {
            String status = instance.getStatus() == InstanceInfo.InstanceStatus.UP ? UP : DOWN;
            String instanceId =
                instance.getInstanceId() != null
                    ? instance.getInstanceId()
                    : instance.getHostName() + ":" + instance.getPort();
            services.add(
                service(
                    application.getName().toLowerCase(Locale.ROOT),
                    KIND_JAVA,
                    instanceId,
                    status,
                    null,
                    "Eureka " + instance.getStatus()));
          }
        }
      } catch (RuntimeException ex) {
        services.add(down(KIND_JAVA, "eureka-client", message(ex)));
      }
    }
    services.add(checkEurekaServer());
    return services;
  }

  private MonitoringSnapshot.ServiceStatus checkEurekaServer() {
    long start = System.nanoTime();
    String url = eurekaBaseUrl() + "/actuator/health";
    try {
      restClient.get().uri(URI.create(url)).retrieve().toBodilessEntity();
      return service("eureka-server", KIND_JAVA, url, UP, elapsedMs(start), "HTTP 200");
    } catch (RuntimeException ex) {
      return service("eureka-server", KIND_JAVA, url, DOWN, elapsedMs(start), message(ex));
    }
  }

  private String eurekaBaseUrl() {
    String zone = eurekaDefaultZone.split(",")[0].trim();
    URI uri = URI.create(zone);
    StringBuilder base = new StringBuilder(uri.getScheme()).append("://").append(uri.getHost());
    if (uri.getPort() > 0) {
      base.append(':').append(uri.getPort());
    }
    return base.toString();
  }

  private MonitoringSnapshot.ServiceStatus checkPayment() {
    long start = System.nanoTime();
    String url = trimTrailingSlash(paymentBaseUrl) + "/health";
    try {
      restClient.get().uri(URI.create(url)).retrieve().toBodilessEntity();
      return service("payment-service", KIND_PYTHON, url, UP, elapsedMs(start), "HTTP 200");
    } catch (RuntimeException ex) {
      return service("payment-service", KIND_PYTHON, url, DOWN, elapsedMs(start), message(ex));
    }
  }

  private MonitoringSnapshot.ServiceStatus checkFulfillment() {
    long start = System.nanoTime();
    String url =
        "http://" + fulfillmentHost + ":" + properties.getFulfillmentHealthPort() + "/healthz";
    try {
      restClient.get().uri(URI.create(url)).retrieve().toBodilessEntity();
      return service("fulfillment-service", KIND_GO, url, UP, elapsedMs(start), "HTTP 200");
    } catch (RuntimeException ex) {
      return service("fulfillment-service", KIND_GO, url, DOWN, elapsedMs(start), message(ex));
    }
  }

  private RabbitCheck checkRabbit() {
    long start = System.nanoTime();
    String base = "http://" + rabbitHost + ":" + properties.getRabbitManagementPort();
    try {
      JsonNode overview =
          restClient
              .get()
              .uri(URI.create(base + "/api/overview"))
              .headers(headers -> headers.setBasicAuth(rabbitUser, rabbitPassword))
              .retrieve()
              .body(JsonNode.class);
      String version =
          overview != null && overview.hasNonNull("rabbitmq_version")
              ? overview.get("rabbitmq_version").asText()
              : "?";
      MonitoringSnapshot.ServiceStatus status =
          service("rabbitmq", KIND_BROKER, base, UP, elapsedMs(start), "RabbitMQ " + version);
      return new RabbitCheck(status, readQueues(base));
    } catch (RuntimeException ex) {
      return new RabbitCheck(
          service("rabbitmq", KIND_BROKER, base, DOWN, elapsedMs(start), message(ex)),
          new QueueRead(List.of(), new MonitoringSnapshot.QueueTotals(0, 0), null));
    }
  }

  private QueueRead readQueues(String base) {
    List<MonitoringSnapshot.QueueStatus> queues = new ArrayList<>();
    long pending = 0;
    long dlq = 0;
    try {
      JsonNode nodes =
          restClient
              .get()
              .uri(URI.create(base + "/api/queues"))
              .headers(headers -> headers.setBasicAuth(rabbitUser, rabbitPassword))
              .retrieve()
              .body(JsonNode.class);
      if (nodes != null) {
        for (JsonNode queue : nodes) {
          if (!rabbitVhost.equals(queue.path("vhost").asText("/"))) {
            continue;
          }
          String name = queue.path("name").asText();
          long messages = queue.path("messages").asLong();
          queues.add(
              new MonitoringSnapshot.QueueStatus(
                  name,
                  messages,
                  queue.path("messages_ready").asLong(),
                  queue.path("messages_unacknowledged").asLong(),
                  queue.path("consumers").asInt()));
          if (DLQ_QUEUE.equals(name)) {
            dlq += messages;
          } else {
            pending += messages;
          }
        }
      }
      return new QueueRead(queues, new MonitoringSnapshot.QueueTotals(pending, dlq), null);
    } catch (RuntimeException ex) {
      return new QueueRead(queues, new MonitoringSnapshot.QueueTotals(pending, dlq), message(ex));
    }
  }

  private static MonitoringSnapshot.ServiceStatus service(
      String name, String kind, String instance, String status, Long latencyMs, String detail) {
    return new MonitoringSnapshot.ServiceStatus(name, kind, instance, status, latencyMs, detail);
  }

  private static MonitoringSnapshot.ServiceStatus down(String kind, String name, String detail) {
    return service(name, kind, name, DOWN, null, detail);
  }

  private static Long elapsedMs(long startNanos) {
    return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startNanos);
  }

  private static String trimTrailingSlash(String value) {
    return value.endsWith("/") ? value.substring(0, value.length() - 1) : value;
  }

  private static String message(RuntimeException ex) {
    if (ex instanceof RestClientResponseException response) {
      return "HTTP " + response.getStatusCode().value();
    }
    Throwable cause = ex.getCause() != null ? ex.getCause() : ex;
    String text = cause.getMessage();
    if (text == null || text.isBlank()) {
      text = cause.getClass().getSimpleName();
    }
    return text.length() > 140 ? text.substring(0, 140) : text;
  }

  private record RabbitCheck(MonitoringSnapshot.ServiceStatus status, QueueRead read) {
    RabbitCheck(MonitoringSnapshot.ServiceStatus status) {
      this(status, new QueueRead(List.of(), new MonitoringSnapshot.QueueTotals(0, 0), null));
    }

    List<MonitoringSnapshot.QueueStatus> queues() {
      return read.queues();
    }

    MonitoringSnapshot.QueueTotals totals() {
      return read.totals();
    }
  }

  private record QueueRead(
      List<MonitoringSnapshot.QueueStatus> queues,
      MonitoringSnapshot.QueueTotals totals,
      String error) {}
}
