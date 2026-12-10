# W2 · Autenticación y sesión

**Responsable propuesto:** Gino
**Depende de:** W1 (solo la parte de app); el backend es independiente
**Desbloquea a:** W4 (checkout con sesión)
**Rama sugerida:** `feat/mobile-w2-auth`

## Objetivo

Autenticación real contra el backend, con sesión persistida en el dispositivo y
cierre de sesión seguro, cumpliendo RF03, RF12 y RNF07.

## Alcance

### Backend: `src/auth-service/` (nuevo)

- Spring Boot 3.4 + web, data-jpa, Eureka, validación, `spring-security-crypto`
  (BCrypt) y JJWT (HS256).
- Base `auth_db` (se agrega a `docker/postgres/02-init-schemas.sql`; en volúmenes
  existentes se documenta el `CREATE DATABASE auth_db`).
- Tabla `users(id, email UNIQUE, password_hash, display_name, created_at)`.
- Endpoints:
  - `POST /api/auth/login` `{email, password}` → `200 {token, expiresAt, user}` o `401`.
  - `GET /api/auth/me` (Bearer) → usuario.
  - `POST /api/auth/logout` → `204` (opcional; el logout local es suficiente).
- Secreto y usuario demo por entorno (`AUTH_JWT_SECRET`, `AUTH_TOKEN_TTL`,
  `AUTH_DEMO_EMAIL`, `AUTH_DEMO_PASSWORD`); se crea al arrancar hasheando la
  contraseña en runtime. Nada de secretos en el repositorio.
- `Dockerfile`, servicio en `compose.yaml` (puerto interno 8085) con healthcheck,
  ruta `/api/auth/**` → `lb://auth-service` en el Gateway y variables en
  `.env.example`.
- Tests unitarios del servicio/controlador y del filtro de token.

### App: `src/mobile/lib/features/auth/`

- `LoginScreen`: correo, contraseña, estados de carga y error.
- `AuthController` (Riverpod): login, logout, restauración de sesión al iniciar.
- Uso de `TokenStore` (W1) para leer/escribir/borrar el token.
- Interceptor de 401 en `dio` → forzar logout.
- Logout: borra token, preferencias y todas las tablas locales (RF12).

## Fuera de alcance

- Autorización por usuario en el backend de pedidos (opcional).
- Registro de usuarios nuevos (el usuario demo basta).

## Definition of Done

- [ ] `POST /api/auth/login` funciona a través del Gateway con el usuario demo.
- [ ] El token persiste entre reinicios y la app entra directo.
- [ ] Un 401 limpia la sesión; logout deja la app sin datos locales.
- [ ] `flutter analyze`/`test` y los tests Java en verde.
- [ ] Evidencias P02 (login + datos remotos) y P03 (modo avión) en `docs/evidencias/mobile/`.
- [ ] `.env.example` documenta las variables nuevas sin valores reales.
