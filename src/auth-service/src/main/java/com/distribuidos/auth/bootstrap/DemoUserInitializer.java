package com.distribuidos.auth.bootstrap;

import com.distribuidos.auth.config.AuthProperties;
import com.distribuidos.auth.model.UserAccount;
import com.distribuidos.auth.repository.UserAccountRepository;
import com.distribuidos.auth.service.AuthService;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

/**
 * Crea el usuario de demostración al arrancar si no existe. La contraseña se hashea en runtime con
 * BCrypt a partir de {@code AUTH_DEMO_PASSWORD}; nunca se guarda en claro ni se registra en logs.
 */
@Component
public class DemoUserInitializer implements ApplicationRunner {

  private static final Logger log = LoggerFactory.getLogger(DemoUserInitializer.class);

  private final UserAccountRepository users;
  private final PasswordEncoder passwordEncoder;
  private final AuthProperties properties;

  /**
   * Crea el inicializador del usuario demo.
   *
   * @param users repositorio de usuarios
   * @param passwordEncoder hasher BCrypt
   * @param properties configuración del usuario demo
   */
  public DemoUserInitializer(
      UserAccountRepository users, PasswordEncoder passwordEncoder, AuthProperties properties) {
    this.users = users;
    this.passwordEncoder = passwordEncoder;
    this.properties = properties;
  }

  @Override
  public void run(ApplicationArguments args) {
    String email = AuthService.normalizeEmail(properties.getDemoUser().getEmail());
    if (users.existsByEmail(email)) {
      log.info("Usuario demo ya registrado: {}", email);
      return;
    }
    UserAccount demo =
        new UserAccount(
            email,
            passwordEncoder.encode(properties.getDemoUser().getPassword()),
            properties.getDemoUser().getDisplayName(),
            Instant.now());
    try {
      users.save(demo);
      log.info("Usuario demo creado: {}", email);
    } catch (DataIntegrityViolationException exception) {
      // Otra instancia pudo crearlo entre el existsByEmail y el save: el índice único manda.
      log.info("Usuario demo ya registrado por otra instancia: {}", email);
    }
  }
}
