import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persistencia del token de sesión.
///
/// El token nunca se guarda en SQLite: solo en el almacenamiento seguro del
/// sistema operativo.
abstract class TokenStore {
  Future<String?> read();

  Future<void> write(String token);

  Future<void> clear();
}

/// Implementación sobre `flutter_secure_storage` (Keystore en Android).
class SecureTokenStore implements TokenStore {
  SecureTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // En Android usa EncryptedSharedPreferences (API 23+, la app
              // tiene minSdk 24).
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  /// Clave interna del token.
  static const tokenKey = 'sdcc_auth_token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    final token = await _storage.read(key: tokenKey);
    return (token == null || token.isEmpty) ? null : token;
  }

  @override
  Future<void> write(String token) =>
      _storage.write(key: tokenKey, value: token);

  @override
  Future<void> clear() => _storage.delete(key: tokenKey);
}
