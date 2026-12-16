package com.distribuidos.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.distribuidos.auth.dto.LoginResponse;
import com.distribuidos.auth.dto.UserResponse;
import com.distribuidos.auth.exception.InvalidCredentialsException;
import com.distribuidos.auth.exception.InvalidTokenException;
import com.distribuidos.auth.model.UserAccount;
import com.distribuidos.auth.repository.UserAccountRepository;
import com.distribuidos.auth.security.JwtService;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

@ExtendWith(MockitoExtension.class)
class AuthServiceTest {

  private static final String PASSWORD = "correct-horse";

  @Mock private UserAccountRepository users;

  @Mock private JwtService jwtService;

  private final PasswordEncoder passwordEncoder = new BCryptPasswordEncoder(4);

  private AuthService authService;

  @BeforeEach
  void setUp() {
    authService = new AuthService(users, passwordEncoder, jwtService);
  }

  @Test
  void loginReturnsTokenAndUserForValidCredentials() {
    UserAccount user = user(1L, "demo@sdcc.local");
    when(users.findByEmail("demo@sdcc.local")).thenReturn(Optional.of(user));
    when(jwtService.issue(1L, "demo@sdcc.local"))
        .thenReturn(new JwtService.IssuedToken("jwt-token", Instant.parse("2026-01-01T00:00:00Z")));

    LoginResponse response = authService.login("  Demo@SDCC.local ", PASSWORD);

    assertThat(response.token()).isEqualTo("jwt-token");
    assertThat(response.expiresAt()).isEqualTo(Instant.parse("2026-01-01T00:00:00Z"));
    assertThat(response.user()).isEqualTo(new UserResponse(1L, "demo@sdcc.local", "Usuario Demo"));
  }

  @Test
  void loginRejectsUnknownEmailWithoutIssuingAToken() {
    when(users.findByEmail("ghost@sdcc.local")).thenReturn(Optional.empty());

    assertThatThrownBy(() -> authService.login("ghost@sdcc.local", PASSWORD))
        .isInstanceOf(InvalidCredentialsException.class);
    verifyNoInteractions(jwtService);
  }

  @Test
  void loginRejectsWrongPasswordWithoutIssuingAToken() {
    when(users.findByEmail("demo@sdcc.local")).thenReturn(Optional.of(user(1L, "demo@sdcc.local")));

    assertThatThrownBy(() -> authService.login("demo@sdcc.local", "wrong-password"))
        .isInstanceOf(InvalidCredentialsException.class);
    verify(jwtService, never()).issue(any(), any());
  }

  @Test
  void currentUserReturnsTheAuthenticatedUser() {
    when(users.findByEmail("demo@sdcc.local")).thenReturn(Optional.of(user(1L, "demo@sdcc.local")));

    UserResponse user = authService.currentUser("Demo@SDCC.local");

    assertThat(user).isEqualTo(new UserResponse(1L, "demo@sdcc.local", "Usuario Demo"));
  }

  @Test
  void currentUserRejectsATokenForADeletedUser() {
    when(users.findByEmail("ghost@sdcc.local")).thenReturn(Optional.empty());

    assertThatThrownBy(() -> authService.currentUser("ghost@sdcc.local"))
        .isInstanceOf(InvalidTokenException.class);
  }

  @Test
  void normalizeEmailTrimsAndLowercases() {
    assertThat(AuthService.normalizeEmail("  Demo@SDCC.Local ")).isEqualTo("demo@sdcc.local");
    assertThat(AuthService.normalizeEmail(null)).isEmpty();
  }

  private UserAccount user(Long id, String email) {
    UserAccount user =
        new UserAccount(email, passwordEncoder.encode(PASSWORD), "Usuario Demo", Instant.now());
    ReflectionTestUtils.setField(user, "id", id);
    return user;
  }
}
