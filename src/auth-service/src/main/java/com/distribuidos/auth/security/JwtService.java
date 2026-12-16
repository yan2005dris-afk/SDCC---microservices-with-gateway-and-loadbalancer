package com.distribuidos.auth.security;

import com.distribuidos.auth.config.AuthProperties;
import com.distribuidos.auth.exception.InvalidTokenException;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import javax.crypto.SecretKey;
import org.springframework.stereotype.Component;

/**
 * Emite y verifica JWT firmados con HS256. El token lleva el id del usuario como {@code sub} y su
 * correo como claim {@code email}; la vigencia sale de {@code AUTH_TOKEN_TTL}.
 */
@Component
public class JwtService {

  private final SecretKey key;
  private final Duration ttl;

  public JwtService(AuthProperties properties) {
    this.key = Keys.hmacShaKeyFor(properties.getJwt().getSecret().getBytes(StandardCharsets.UTF_8));
    this.ttl = properties.getJwt().getTtl();
  }

  /**
   * Emite un token para el usuario indicado.
   *
   * @param userId id persistido del usuario (claim {@code sub})
   * @param email correo del usuario (claim {@code email})
   * @return el token compacto y su instante de expiración
   */
  public IssuedToken issue(Long userId, String email) {
    Instant now = Instant.now();
    Instant expiresAt = now.plus(ttl);
    String token =
        Jwts.builder()
            .subject(String.valueOf(userId))
            .claim("email", email)
            .issuedAt(Date.from(now))
            .expiration(Date.from(expiresAt))
            .signWith(key, Jwts.SIG.HS256)
            .compact();
    return new IssuedToken(token, expiresAt);
  }

  /**
   * Verifica la firma y la expiración del token.
   *
   * @param token JWT compacto
   * @return identidad contenida en el token
   * @throws InvalidTokenException si el token no es válido, está alterado o expiró
   */
  public AuthenticatedUser parse(String token) {
    try {
      Claims claims = Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload();
      String email = claims.get("email", String.class);
      if (claims.getSubject() == null || email == null || email.isBlank()) {
        throw new InvalidTokenException();
      }
      return new AuthenticatedUser(Long.valueOf(claims.getSubject()), email);
    } catch (JwtException | IllegalArgumentException exception) {
      throw new InvalidTokenException("Token inválido o expirado", exception);
    }
  }

  /** Token emitido junto con el instante en que deja de ser válido. */
  public record IssuedToken(String value, Instant expiresAt) {}

  /** Identidad ya verificada de la petición. */
  public record AuthenticatedUser(Long userId, String email) {}
}
