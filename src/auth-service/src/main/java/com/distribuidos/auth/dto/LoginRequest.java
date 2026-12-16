package com.distribuidos.auth.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;

/** Payload de {@code POST /api/auth/login}. */
public record LoginRequest(
    @NotBlank(message = "email es requerido") @Email(message = "email inválido") String email,
    @NotBlank(message = "password es requerido") String password) {}
