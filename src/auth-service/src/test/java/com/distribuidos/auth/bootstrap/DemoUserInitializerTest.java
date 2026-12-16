package com.distribuidos.auth.bootstrap;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.distribuidos.auth.config.AuthProperties;
import com.distribuidos.auth.model.UserAccount;
import com.distribuidos.auth.repository.UserAccountRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.boot.ApplicationArguments;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

@ExtendWith(MockitoExtension.class)
class DemoUserInitializerTest {

  @Mock private UserAccountRepository users;

  private final PasswordEncoder passwordEncoder = new BCryptPasswordEncoder(4);

  private final ApplicationArguments args = mock(ApplicationArguments.class);

  private DemoUserInitializer initializer;

  @BeforeEach
  void setUp() {
    AuthProperties properties = new AuthProperties();
    properties.getDemoUser().setEmail("  Demo@SDCC.local ");
    properties.getDemoUser().setPassword("demo-password");
    properties.getDemoUser().setDisplayName("Usuario Demo");
    initializer = new DemoUserInitializer(users, passwordEncoder, properties);
  }

  @Test
  void createsTheDemoUserHashingThePasswordAtRuntime() {
    when(users.existsByEmail("demo@sdcc.local")).thenReturn(false);

    initializer.run(args);

    ArgumentCaptor<UserAccount> saved = ArgumentCaptor.forClass(UserAccount.class);
    verify(users).save(saved.capture());
    assertThat(saved.getValue().getEmail()).isEqualTo("demo@sdcc.local");
    assertThat(saved.getValue().getDisplayName()).isEqualTo("Usuario Demo");
    assertThat(saved.getValue().getPasswordHash()).isNotEqualTo("demo-password");
    assertThat(passwordEncoder.matches("demo-password", saved.getValue().getPasswordHash()))
        .isTrue();
  }

  @Test
  void skipsCreationWhenTheUserAlreadyExists() {
    when(users.existsByEmail("demo@sdcc.local")).thenReturn(true);

    initializer.run(args);

    verify(users, never()).save(any());
  }

  @Test
  void toleratesAConcurrentCreationByAnotherInstance() {
    when(users.existsByEmail("demo@sdcc.local")).thenReturn(false);
    when(users.save(any())).thenThrow(new DataIntegrityViolationException("duplicate"));

    initializer.run(args);

    verify(users).save(any());
  }
}
