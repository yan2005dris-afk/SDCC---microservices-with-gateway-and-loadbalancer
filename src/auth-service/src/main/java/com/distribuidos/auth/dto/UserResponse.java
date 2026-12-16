package com.distribuidos.auth.dto;

import com.distribuidos.auth.model.UserAccount;

/** Usuario expuesto por la API (nunca incluye el hash de la contraseña). */
public record UserResponse(Long id, String email, String displayName) {

  public static UserResponse from(UserAccount user) {
    return new UserResponse(user.getId(), user.getEmail(), user.getDisplayName());
  }
}
