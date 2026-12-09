package com.distribuidos.order.saga;

import java.time.OffsetDateTime;

public record InboxEventMetadata(
    String eventId,
    String eventType,
    String consumerName,
    String correlationId,
    OffsetDateTime occurredAt,
    String aggregateId) {}
