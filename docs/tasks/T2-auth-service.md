# T2 — Auth service + sesión

**Rama:** `feat/mobile-t2-auth`  
**Depende de:** T1 (scaffold y `TokenStore`)  
**RF:** RF03 (autenticación), RF12 (cierre de sesión seguro)  
**Pruebas:** P02 (login + datos reales), P03 (modo avión — sesión persiste)

---

## Parte A — Backend: `src/auth-service/` (nuevo)

### A1. Proyecto Spring Boot

- [ ] Generar `src/auth-service/` con Spring Initializr:
  - `spring-boot-starter-web`, `spring-boot-starter-data-jpa`
  - `spring-cloud-starter-netflix-eureka-client`
  - `spring-security-crypto` (BCrypt)
  - `jjwt-api`, `jjwt-impl`, `jjwt-jackson`
  - `spring-boot-starter-validation`
- [ ] `pom.xml` hijo del `src/pom.xml` padre (módulo Maven)

### A2. Base de datos

- [ ] Agregar `CREATE DATABASE auth_db;` a `docker/postgres/02-init-schemas.sql`
- [ ] Entity `User(id UUID PK, email UNIQUE, passwordHash, displayName, createdAt)`
- [ ] `UserRepository extends JpaRepository`

### A3. Lógica de negocio

- [ ] `AuthService`:
  - `login(email, password)` → verifica BCrypt → genera JWT (HS256, `AUTH_TOKEN_TTL`)
  - `validateToken(token)` → retorna email/claims o lanza excepción
  - Usuario demo creado al arrancar hasheando `AUTH_DEMO_PASSWORD` con BCrypt
- [ ] `JwtUtil` con `generateToken`, `validateToken`, `extractEmail`

### A4. Endpoints REST

```
POST /api/auth/login   {email, password} → 200 {token, expiresAt, user{id,email,displayName}} | 401
GET  /api/auth/me      Authorization: Bearer <token> → 200 {id, email, displayName}
POST /api/auth/logout  → 204  (opcional, basta con logout local)
```

- [ ] `AuthController` con `@RestController` y validación de inputs
- [ ] Manejo de `401 Unauthorized` con body `{error: "credenciales inválidas"}`

### A5. Variables de entorno

Variables en `.env.example` (sin valores reales):
```
AUTH_JWT_SECRET=
AUTH_TOKEN_TTL=3600
AUTH_DEMO_EMAIL=
AUTH_DEMO_PASSWORD=
```

### A6. Docker y Gateway

- [ ] `src/auth-service/Dockerfile` (multi-stage, imagen `eclipse-temurin:21-jre`)
- [ ] Servicio en `compose.yaml` (puerto interno 8085, healthcheck a `/actuator/health`)
- [ ] Ruta en el Gateway: `/api/auth/**` → `lb://auth-service`
- [ ] Variables de entorno documentadas en `docker/auth-service.env.example`

### A7. Tests Java

- [ ] Test unitario de `AuthService` (login correcto, contraseña incorrecta)
- [ ] Test unitario de `JwtUtil` (generar + validar)
- [ ] Test de integración del endpoint `POST /api/auth/login`

---

## Parte B — App Flutter: `lib/features/auth/`

### B1. `LoginScreen`

- [ ] Campos: correo, contraseña (con toggle de visibilidad)
- [ ] Botón "Ingresar" con estado de carga (spinner mientras llama al backend)
- [ ] Mensaje de error si las credenciales son incorrectas o hay fallo de red
- [ ] No permite doble submit mientras está cargando

### B2. `AuthController` (Riverpod)

- [ ] `AuthState`: `unauthenticated`, `loading`, `authenticated(User)`, `error(msg)`
- [ ] `login(email, password)`:
  1. Llama `POST /api/auth/login` vía `dio`
  2. Guarda token en `TokenStore`
  3. Guarda datos básicos del usuario en `SharedPreferences`
  4. Navega a `/`
- [ ] `restoreSession()`: al arrancar la app, si hay token → `GET /api/auth/me`; si falla con 401 → borrar token
- [ ] `logout()`: borra token, preferencias y todas las tablas SQLite (RF12)

### B3. Manejo de 401

- [ ] Interceptor en `dio`: si respuesta es 401 → llamar `AuthController.logout()` → navegar a `/login`
- [ ] No muestra pantalla en blanco: siempre navega a login

### B4. Tests Flutter

- [ ] Test de `LoginScreen` (render, error visible, spinner visible)
- [ ] Test de `AuthController` con `dio` mockeado

---

## Definition of Done

- [ ] `POST /api/auth/login` responde a través del Gateway con el usuario demo
- [ ] El token persiste entre reinicios; la app entra sin pedir login de nuevo
- [ ] Un `401` limpia la sesión y redirige a login
- [ ] `logout()` deja la app sin datos locales (tablas SQLite vacías, token borrado)
- [ ] `flutter analyze` y `flutter test` en verde
- [ ] Tests Java de `auth-service` en verde (`mvn test`)
- [ ] No hay secretos ni contraseñas en el repositorio
- [ ] Evidencias P02 y P03 en `docs/evidencias/mobile/`

## Archivos propios

```
src/auth-service/**
src/mobile/lib/features/auth/**
src/mobile/test/features/auth/**
docker/postgres/02-init-schemas.sql  (solo agregar línea auth_db)
compose.yaml                          (solo agregar servicio auth-service)
.env.example                          (solo agregar variables AUTH_*)
```
