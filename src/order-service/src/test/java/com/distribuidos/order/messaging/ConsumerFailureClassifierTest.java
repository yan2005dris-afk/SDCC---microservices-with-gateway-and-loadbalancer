package com.distribuidos.order.messaging;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.core.JsonParseException;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.transaction.CannotCreateTransactionException;

class ConsumerFailureClassifierTest {

  private final ConsumerFailureClassifier classifier = new ConsumerFailureClassifier();

  @Test
  void permanentCausesAreNotRetried() {
    assertThat(classifier.isTransient(new RuntimeException(new JsonParseException(null, "json"))))
        .isFalse();
    assertThat(classifier.isTransient(new IllegalArgumentException())).isFalse();
    assertThat(classifier.isTransient(new PermanentMessageException("invalid"))).isFalse();
    assertThat(classifier.isTransient(new DataIntegrityViolationException("not null"))).isFalse();
  }

  @Test
  void connectionAndUnclassifiedFailuresAreRetried() {
    assertThat(classifier.isTransient(new CannotCreateTransactionException("db offline"))).isTrue();
    assertThat(classifier.isTransient(new RuntimeException("unclassified"))).isTrue();
  }
}
