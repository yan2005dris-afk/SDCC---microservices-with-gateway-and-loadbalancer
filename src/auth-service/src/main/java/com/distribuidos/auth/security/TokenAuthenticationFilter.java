package com.distribuidos.auth.security;

import com.distribuidos.auth.exception.InvalidTokenException;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ProblemDetail;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Exige un token JWT válido ({@code Authorization: Bearer <token>}) en los endpoints protegidos de
 * {@code /api/auth/**}. Los públicos (login y logout) pasan sin token.
 *
 * <p>Si el token es válido deja el correo autenticado como atributo de la petición; los
 * controladores lo leen con {@code @RequestAttribute}. La respuesta de error es un RFC 7807.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 10)
public class TokenAuthenticationFilter extends OncePerRequestFilter {

  /** Atributo de la petición con el correo ya verificado. */
  public static final String AUTHENTICATED_EMAIL_ATTRIBUTE = "authenticatedEmail";

  private static final String BEARER_PREFIX = "Bearer ";

  private static final Set<String> PUBLIC_PATHS = Set.of("/api/auth/login", "/api/auth/logout");

  private final JwtService jwtService;
  private final ObjectMapper objectMapper;

  public TokenAuthenticationFilter(JwtService jwtService, ObjectMapper objectMapper) {
    this.jwtService = jwtService;
    this.objectMapper = objectMapper;
  }

  @Override
  protected boolean shouldNotFilter(HttpServletRequest request) {
    String path = request.getRequestURI();
    return !path.startsWith("/api/auth/") || PUBLIC_PATHS.contains(path);
  }

  @Override
  protected void doFilterInternal(
      HttpServletRequest request, HttpServletResponse response, FilterChain chain)
      throws ServletException, IOException {
    String token = bearerToken(request);
    if (token == null) {
      unauthorized(request, response, "Token Bearer requerido");
      return;
    }
    try {
      JwtService.AuthenticatedUser user = jwtService.parse(token);
      request.setAttribute(AUTHENTICATED_EMAIL_ATTRIBUTE, user.email());
      chain.doFilter(request, response);
    } catch (InvalidTokenException exception) {
      unauthorized(request, response, exception.getMessage());
    }
  }

  private static String bearerToken(HttpServletRequest request) {
    String header = request.getHeader(HttpHeaders.AUTHORIZATION);
    if (header == null
        || !header.regionMatches(true, 0, BEARER_PREFIX, 0, BEARER_PREFIX.length())) {
      return null;
    }
    String token = header.substring(BEARER_PREFIX.length()).trim();
    return token.isEmpty() ? null : token;
  }

  private void unauthorized(HttpServletRequest request, HttpServletResponse response, String detail)
      throws IOException {
    ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.UNAUTHORIZED, detail);
    problem.setInstance(URI.create(request.getRequestURI()));

    response.setStatus(HttpStatus.UNAUTHORIZED.value());
    response.setContentType(MediaType.APPLICATION_PROBLEM_JSON_VALUE);
    response.setCharacterEncoding(StandardCharsets.UTF_8.name());
    response.setHeader(HttpHeaders.WWW_AUTHENTICATE, "Bearer");
    objectMapper.writeValue(response.getWriter(), problem);
  }
}
