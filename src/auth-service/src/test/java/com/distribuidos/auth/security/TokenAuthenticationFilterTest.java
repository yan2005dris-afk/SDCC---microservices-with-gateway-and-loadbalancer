package com.distribuidos.auth.security;

import static com.distribuidos.auth.security.TokenAuthenticationFilter.AUTHENTICATED_EMAIL_ATTRIBUTE;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.distribuidos.auth.exception.InvalidTokenException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

class TokenAuthenticationFilterTest {

  private final JwtService jwtService = mock(JwtService.class);

  private final TokenAuthenticationFilter filter =
      new TokenAuthenticationFilter(jwtService, new ObjectMapper());

  @Test
  void rejectsRequestWithoutAuthorizationHeader() throws Exception {
    MockHttpServletResponse response = new MockHttpServletResponse();
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(meRequest(), response, (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isFalse();
    assertThat(response.getStatus()).isEqualTo(401);
    assertThat(response.getContentType()).startsWith(MediaType.APPLICATION_PROBLEM_JSON_VALUE);
    assertThat(response.getHeader(HttpHeaders.WWW_AUTHENTICATE)).isEqualTo("Bearer");
    assertThat(response.getContentAsString())
        .contains("\"status\":401")
        .contains("Token Bearer requerido");
  }

  @Test
  void rejectsNonBearerAuthorizationScheme() throws Exception {
    MockHttpServletRequest request = meRequest();
    request.addHeader(HttpHeaders.AUTHORIZATION, "Basic dXNlcjpwYXNz");
    MockHttpServletResponse response = new MockHttpServletResponse();
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(request, response, (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isFalse();
    assertThat(response.getStatus()).isEqualTo(401);
  }

  @Test
  void rejectsInvalidToken() throws Exception {
    when(jwtService.parse("bad-token")).thenThrow(new InvalidTokenException());
    MockHttpServletRequest request = meRequest();
    request.addHeader(HttpHeaders.AUTHORIZATION, "Bearer bad-token");
    MockHttpServletResponse response = new MockHttpServletResponse();
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(request, response, (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isFalse();
    assertThat(response.getStatus()).isEqualTo(401);
    assertThat(response.getContentAsString()).contains("Token inválido o expirado");
  }

  @Test
  void authenticatesValidTokenAndExposesTheEmail() throws Exception {
    when(jwtService.parse("good-token"))
        .thenReturn(new JwtService.AuthenticatedUser(1L, "demo@sdcc.local"));
    MockHttpServletRequest request = meRequest();
    request.addHeader(HttpHeaders.AUTHORIZATION, "Bearer good-token");
    MockHttpServletResponse response = new MockHttpServletResponse();
    AtomicReference<Object> attribute = new AtomicReference<>();

    filter.doFilter(
        request,
        response,
        (req, res) -> attribute.set(req.getAttribute(AUTHENTICATED_EMAIL_ATTRIBUTE)));

    assertThat(attribute.get()).isEqualTo("demo@sdcc.local");
    assertThat(response.getStatus()).isEqualTo(200);
  }

  @Test
  void acceptsBearerSchemeCaseInsensitively() throws Exception {
    when(jwtService.parse("good-token"))
        .thenReturn(new JwtService.AuthenticatedUser(1L, "demo@sdcc.local"));
    MockHttpServletRequest request = meRequest();
    request.addHeader(HttpHeaders.AUTHORIZATION, "bearer good-token");
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(request, new MockHttpServletResponse(), (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isTrue();
  }

  @Test
  void letsLoginThroughWithoutToken() throws Exception {
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(
        new MockHttpServletRequest("POST", "/api/auth/login"),
        new MockHttpServletResponse(),
        (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isTrue();
  }

  @Test
  void letsLogoutThroughWithoutToken() throws Exception {
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(
        new MockHttpServletRequest("POST", "/api/auth/logout"),
        new MockHttpServletResponse(),
        (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isTrue();
  }

  @Test
  void ignoresPathsOutsideTheAuthApi() throws Exception {
    AtomicBoolean chainCalled = new AtomicBoolean(false);

    filter.doFilter(
        new MockHttpServletRequest("GET", "/actuator/health"),
        new MockHttpServletResponse(),
        (req, res) -> chainCalled.set(true));

    assertThat(chainCalled).isTrue();
  }

  private static MockHttpServletRequest meRequest() {
    return new MockHttpServletRequest("GET", "/api/auth/me");
  }
}
