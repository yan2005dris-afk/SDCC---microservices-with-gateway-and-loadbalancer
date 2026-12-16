package com.distribuidos.auth.controller;

import com.distribuidos.auth.dto.LoginRequest;
import com.distribuidos.auth.dto.LoginResponse;
import com.distribuidos.auth.dto.UserResponse;
import com.distribuidos.auth.security.TokenAuthenticationFilter;
import com.distribuidos.auth.service.AuthService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Endpoints de autenticación expuestos a través del Gateway en {@code /api/auth/**}. */
@RestController
@RequestMapping("/api/auth")
public class AuthController {

  private final AuthService authService;

  public AuthController(AuthService authService) {
    this.authService = authService;
  }

  @PostMapping("/login")
  public LoginResponse login(@Valid @RequestBody LoginRequest request) {
    return authService.login(request.email(), request.password());
  }

  @GetMapping("/me")
  public UserResponse me(
      @RequestAttribute(TokenAuthenticationFilter.AUTHENTICATED_EMAIL_ATTRIBUTE) String email) {
    return authService.currentUser(email);
  }

  /**
   * El JWT es sin estado: el cierre real ocurre en el cliente al borrar el token. Se expone el
   * endpoint para que la app tenga una llamada de logout explícita.
   */
  @PostMapping("/logout")
  @ResponseStatus(HttpStatus.NO_CONTENT)
  public void logout() {}
}
