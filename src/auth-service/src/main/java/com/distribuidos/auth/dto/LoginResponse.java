package com.distribuidos.auth.dto;

import java.time.Instant;

/** Respuesta de {@code POST /api/auth/login}: token emitido, expiración y usuario. */
public record LoginResponse(String token, Instant expiresAt, UserResponse user) {}
