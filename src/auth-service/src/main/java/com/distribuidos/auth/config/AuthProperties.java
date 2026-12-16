package com.distribuidos.auth.config;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * Configuración de {@code auth-service} bajo el prefijo {@code auth}: secreto y vigencia del JWT y
 * credenciales del usuario de demostración. Todo se sobreescribe por variables de entorno.
 */
@ConfigurationProperties(prefix = "auth")
@Validated
public class AuthProperties {

  @Valid private final Jwt jwt = new Jwt();

  @Valid private final DemoUser demoUser = new DemoUser();

  public Jwt getJwt() {
    return jwt;
  }

  public DemoUser getDemoUser() {
    return demoUser;
  }

  /** Secreto HS256 y tiempo de vida del token. */
  public static class Jwt {

    @NotBlank(message = "AUTH_JWT_SECRET es obligatorio")
    @Size(
        min = 32,
        message = "AUTH_JWT_SECRET debe tener al menos 32 caracteres para firmar con HS256")
    private String secret;

    @NotNull private Duration ttl = Duration.ofHours(8);

    public String getSecret() {
      return secret;
    }

    public void setSecret(String secret) {
      this.secret = secret;
    }

    public Duration getTtl() {
      return ttl;
    }

    public void setTtl(Duration ttl) {
      this.ttl = ttl;
    }
  }

  /** Usuario de demostración que se crea al arrancar si no existe. */
  public static class DemoUser {

    @NotBlank private String email;

    @NotBlank private String password;

    @NotBlank private String displayName = "Usuario Demo";

    public String getEmail() {
      return email;
    }

    public void setEmail(String email) {
      this.email = email;
    }

    public String getPassword() {
      return password;
    }

    public void setPassword(String password) {
      this.password = password;
    }

    public String getDisplayName() {
      return displayName;
    }

    public void setDisplayName(String displayName) {
      this.displayName = displayName;
    }
  }
}
