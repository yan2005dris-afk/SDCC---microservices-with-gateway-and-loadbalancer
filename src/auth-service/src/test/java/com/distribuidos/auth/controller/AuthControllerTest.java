package com.distribuidos.auth.controller;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.distribuidos.auth.dto.LoginResponse;
import com.distribuidos.auth.dto.UserResponse;
import com.distribuidos.auth.exception.InvalidCredentialsException;
import com.distribuidos.auth.exception.InvalidTokenException;
import com.distribuidos.auth.observability.InstanceIdentity;
import com.distribuidos.auth.security.JwtService;
import com.distribuidos.auth.service.AuthService;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

@WebMvcTest(AuthController.class)
@Import(InstanceIdentity.class)
class AuthControllerTest {

  private static final String LOGIN_URL = "/api/auth/login";
  private static final String LOGOUT_URL = "/api/auth/logout";
  private static final String ME_URL = "/api/auth/me";

  @Autowired private MockMvc mockMvc;

  @MockitoBean private AuthService authService;

  @MockitoBean private JwtService jwtService;

  @Test
  void loginReturnsTheIssuedToken() throws Exception {
    when(authService.login("demo@sdcc.local", "secret"))
        .thenReturn(
            new LoginResponse(
                "jwt-token",
                Instant.parse("2026-01-01T00:00:00Z"),
                new UserResponse(1L, "demo@sdcc.local", "Usuario Demo")));

    mockMvc
        .perform(
            post(LOGIN_URL)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"demo@sdcc.local\",\"password\":\"secret\"}"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.token").value("jwt-token"))
        .andExpect(jsonPath("$.expiresAt").value("2026-01-01T00:00:00Z"))
        .andExpect(jsonPath("$.user.id").value(1))
        .andExpect(jsonPath("$.user.email").value("demo@sdcc.local"))
        .andExpect(jsonPath("$.user.displayName").value("Usuario Demo"));
  }

  @Test
  void loginReturns401ProblemDetailForInvalidCredentials() throws Exception {
    when(authService.login(anyString(), anyString())).thenThrow(new InvalidCredentialsException());

    mockMvc
        .perform(
            post(LOGIN_URL)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"demo@sdcc.local\",\"password\":\"wrong\"}"))
        .andExpect(status().isUnauthorized())
        .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON))
        .andExpect(jsonPath("$.status").value(401))
        .andExpect(jsonPath("$.detail").value("Credenciales inválidas"))
        .andExpect(jsonPath("$.instance").value(LOGIN_URL));
  }

  @Test
  void loginRejectsBlankPassword() throws Exception {
    mockMvc
        .perform(
            post(LOGIN_URL)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"demo@sdcc.local\",\"password\":\"\"}"))
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.detail").value("password es requerido"));
  }

  @Test
  void loginRejectsInvalidEmail() throws Exception {
    mockMvc
        .perform(
            post(LOGIN_URL)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"not-an-email\",\"password\":\"secret\"}"))
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.detail").value("email inválido"));
  }

  @Test
  void loginRejectsMalformedJson() throws Exception {
    mockMvc
        .perform(post(LOGIN_URL).contentType(MediaType.APPLICATION_JSON).content("{not-json"))
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.detail").value("Cuerpo de solicitud inválido"));
  }

  @Test
  void meReturnsTheUserOfTheBearerToken() throws Exception {
    when(jwtService.parse("good-token"))
        .thenReturn(new JwtService.AuthenticatedUser(1L, "demo@sdcc.local"));
    when(authService.currentUser("demo@sdcc.local"))
        .thenReturn(new UserResponse(1L, "demo@sdcc.local", "Usuario Demo"));

    mockMvc
        .perform(get(ME_URL).header("Authorization", "Bearer good-token"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.email").value("demo@sdcc.local"))
        .andExpect(jsonPath("$.displayName").value("Usuario Demo"));
  }

  @Test
  void meWithoutTokenReturns401ProblemDetail() throws Exception {
    mockMvc
        .perform(get(ME_URL))
        .andExpect(status().isUnauthorized())
        .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_PROBLEM_JSON))
        .andExpect(jsonPath("$.status").value(401))
        .andExpect(jsonPath("$.detail").value("Token Bearer requerido"))
        .andExpect(jsonPath("$.instance").value(ME_URL));
  }

  @Test
  void meWithInvalidTokenReturns401ProblemDetail() throws Exception {
    when(jwtService.parse("bad-token")).thenThrow(new InvalidTokenException());

    mockMvc
        .perform(get(ME_URL).header("Authorization", "Bearer bad-token"))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.detail").value("Token inválido o expirado"));
  }

  @Test
  void logoutReturnsNoContentWithoutToken() throws Exception {
    mockMvc.perform(post(LOGOUT_URL)).andExpect(status().isNoContent());
  }

  @Test
  void responsesCarryCorrelationAndInstanceHeaders() throws Exception {
    MvcResult result = mockMvc.perform(post(LOGOUT_URL)).andReturn();

    assertThat(result.getResponse().getHeader("X-Instance-Id")).startsWith("auth-service");
    assertThat(result.getResponse().getHeader("X-Correlation-Id")).isNotBlank();
  }
}
