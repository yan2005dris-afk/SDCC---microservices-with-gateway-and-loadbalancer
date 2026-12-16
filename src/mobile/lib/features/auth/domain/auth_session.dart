import 'auth_user.dart';
import 'jwt_claims.dart';

/// Respuesta de `POST /api/auth/login`: token, expiración y usuario.
class AuthSession {
  const AuthSession({
    required this.token,
    required this.expiresAt,
    required this.user,
  });

  final String token;
  final DateTime expiresAt;
  final AuthUser user;

  /// Parsea el cuerpo del login.
  ///
  /// [expiresAt] puede llegar como ISO-8601 (backend) o faltar; en ese caso se
  /// usa el `exp` del propio JWT. Lanza [FormatException] si no hay forma de
  /// conocer la expiración o falta el token.
  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final token = (json['token'] as String?)?.trim();
    if (token == null || token.isEmpty) {
      throw const FormatException('La respuesta del login no trae token.');
    }

    final userJson = json['user'];
    final user = userJson is Map<String, dynamic>
        ? AuthUser.fromJson(userJson)
        : const AuthUser(id: '', email: '');

    final expiresAt =
        _parseExpiresAt(json['expiresAt']) ??
        JwtClaims.decode(token)?.expiresAt;
    if (expiresAt == null) {
      throw const FormatException('La respuesta del login no trae expiración.');
    }

    return AuthSession(token: token, expiresAt: expiresAt, user: user);
  }

  static DateTime? _parseExpiresAt(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }
}
