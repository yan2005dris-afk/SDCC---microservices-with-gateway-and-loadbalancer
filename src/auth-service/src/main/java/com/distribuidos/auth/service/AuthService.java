package com.distribuidos.auth.service;

import com.distribuidos.auth.dto.LoginResponse;
import com.distribuidos.auth.dto.UserResponse;
import com.distribuidos.auth.exception.InvalidCredentialsException;
import com.distribuidos.auth.exception.InvalidTokenException;
import com.distribuidos.auth.model.UserAccount;
import com.distribuidos.auth.repository.UserAccountRepository;
import com.distribuidos.auth.security.JwtService;
import java.util.Locale;
import java.util.Optional;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Reglas de autenticación: verificación de credenciales y emisión de tokens. */
@Service
public class AuthService {

  private final UserAccountRepository users;
  private final PasswordEncoder passwordEncoder;
  private final JwtService jwtService;

  /**
   * Crea el servicio de autenticación.
   *
   * @param users repositorio de usuarios
   * @param passwordEncoder verificador de hashes BCrypt
   * @param jwtService emisor y verificador de tokens
   */
  public AuthService(
      UserAccountRepository users, PasswordEncoder passwordEncoder, JwtService jwtService) {
    this.users = users;
    this.passwordEncoder = passwordEncoder;
    this.jwtService = jwtService;
  }

  /**
   * Verifica las credenciales y emite un token.
   *
   * @param email correo (se normaliza a minúsculas)
   * @param password contraseña en claro recibida por HTTPS
   * @return token, expiración y datos públicos del usuario
   * @throws InvalidCredentialsException si el usuario no existe o la contraseña no coincide
   */
  @Transactional(readOnly = true)
  public LoginResponse login(String email, String password) {
    Optional<UserAccount> found = users.findByEmail(normalizeEmail(email));
    if (found.isEmpty() || !passwordEncoder.matches(password, found.get().getPasswordHash())) {
      throw new InvalidCredentialsException();
    }
    UserAccount user = found.get();
    JwtService.IssuedToken token = jwtService.issue(user.getId(), user.getEmail());
    return new LoginResponse(token.value(), token.expiresAt(), UserResponse.from(user));
  }

  /**
   * Devuelve el usuario del token ya verificado.
   *
   * @param email correo autenticado por el filtro
   * @return datos públicos del usuario
   * @throws InvalidTokenException si el usuario ya no existe
   */
  @Transactional(readOnly = true)
  public UserResponse currentUser(String email) {
    return users
        .findByEmail(normalizeEmail(email))
        .map(UserResponse::from)
        .orElseThrow(InvalidTokenException::new);
  }

  /** Normaliza un correo para comparaciones: sin espacios y en minúsculas. */
  public static String normalizeEmail(String email) {
    return email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
  }
}
