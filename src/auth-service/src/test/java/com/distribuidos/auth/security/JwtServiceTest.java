package com.distribuidos.auth.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.distribuidos.auth.config.AuthProperties;
import com.distribuidos.auth.exception.InvalidTokenException;
import java.time.Duration;
import java.time.Instant;
import org.junit.jupiter.api.Test;

class JwtServiceTest {

  private static final String SECRET = "unit_test_secret_with_at_least_32_chars";

  private final JwtService jwtService = service(SECRET, Duration.ofHours(1));

  @Test
  void issuedTokenRoundTripsTheUserIdentity() {
    JwtService.IssuedToken issued = jwtService.issue(7L, "demo@sdcc.local");

    JwtService.AuthenticatedUser parsed = jwtService.parse(issued.value());

    assertThat(parsed.userId()).isEqualTo(7L);
    assertThat(parsed.email()).isEqualTo("demo@sdcc.local");
    assertThat(issued.expiresAt()).isAfter(Instant.now());
  }

  @Test
  void rejectsExpiredToken() {
    JwtService expired = service(SECRET, Duration.ofSeconds(-60));
    String token = expired.issue(1L, "demo@sdcc.local").value();

    assertThatThrownBy(() -> expired.parse(token)).isInstanceOf(InvalidTokenException.class);
  }

  @Test
  void rejectsTokenSignedWithAnotherSecret() {
    String token =
        service("another_secret_with_at_least_32_chars_ok", Duration.ofHours(1))
            .issue(1L, "demo@sdcc.local")
            .value();

    assertThatThrownBy(() -> jwtService.parse(token)).isInstanceOf(InvalidTokenException.class);
  }

  @Test
  void rejectsTamperedToken() {
    String token = jwtService.issue(1L, "demo@sdcc.local").value();

    assertThatThrownBy(() -> jwtService.parse(token + "x"))
        .isInstanceOf(InvalidTokenException.class);
  }

  @Test
  void rejectsMalformedToken() {
    assertThatThrownBy(() -> jwtService.parse("not-a-jwt"))
        .isInstanceOf(InvalidTokenException.class);
  }

  private static JwtService service(String secret, Duration ttl) {
    AuthProperties properties = new AuthProperties();
    properties.getJwt().setSecret(secret);
    properties.getJwt().setTtl(ttl);
    return new JwtService(properties);
  }
}
