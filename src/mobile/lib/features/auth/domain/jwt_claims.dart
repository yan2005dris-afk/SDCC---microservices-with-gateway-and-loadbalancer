import 'dart:convert';

import 'auth_user.dart';

/// Claims del JWT que necesita la app para restaurar la sesión sin red.
///
/// Solo se decodifica el payload (base64url): la firma la valida el backend.
/// El chequeo local de `exp` evita entrar con un token vencido cuando no hay
/// conexión para preguntarle a `auth-service`.
class JwtClaims {
  const JwtClaims({required this.expiresAt, this.subject, this.email});

  /// `exp` del token, en UTC.
  final DateTime expiresAt;

  /// `sub`: id del usuario.
  final String? subject;

  /// `email` del usuario.
  final String? email;

  /// ¿El token ya no es válido en [now]?
  bool isExpired(DateTime now) => !expiresAt.isAfter(now.toUtc());

  /// Usuario mínimo reconstruido desde el token (sin red).
  AuthUser toUser() =>
      AuthUser(id: subject ?? '', email: email ?? '', displayName: email);

  /// Decodifica el payload de [token], o `null` si no es un JWT legible con
  /// `exp` numérico.
  static JwtClaims? decode(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final json = jsonDecode(payload);
      if (json is! Map<String, dynamic>) return null;
      final exp = json['exp'];
      if (exp is! num) return null;
      return JwtClaims(
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          exp.toInt() * 1000,
          isUtc: true,
        ),
        subject: json['sub']?.toString(),
        email: json['email']?.toString(),
      );
    } on FormatException {
      // Payload que no es base64url o no es JSON: token ilegible.
      return null;
    }
  }
}
