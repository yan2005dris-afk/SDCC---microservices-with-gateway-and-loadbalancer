import 'package:shared_preferences/shared_preferences.dart';

import '../domain/auth_user.dart';

/// Almacén local de metadatos no sensibles de la última sesión.
abstract interface class SessionPreferences {
  Future<AuthUser?> readUser();

  Future<String?> readEmail();

  Future<void> saveUser(AuthUser user);

  Future<void> clear();
}

/// Persistencia en [SharedPreferences] para restaurar el perfil sin red.
class SharedPreferencesSessionPreferences implements SessionPreferences {
  static const String idKey = 'auth.user.id';
  static const String emailKey = 'auth.user.email';
  static const String displayNameKey = 'auth.user.displayName';

  @override
  Future<String?> readEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(emailKey)?.trim();
    if (email == null || email.isEmpty) {
      return null;
    }
    return email;
  }

  @override
  Future<AuthUser?> readUser() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(emailKey)?.trim();
    if (email == null || email.isEmpty) {
      return null;
    }
    final id = prefs.getString(idKey) ?? '';
    final rawName = prefs.getString(displayNameKey)?.trim();
    final displayName = (rawName == null || rawName.isEmpty) ? null : rawName;
    return AuthUser(id: id, email: email, displayName: displayName);
  }

  @override
  Future<void> saveUser(AuthUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(idKey, user.id);
    await prefs.setString(emailKey, user.email.trim());
    final displayName = user.displayName?.trim();
    if (displayName == null || displayName.isEmpty) {
      await prefs.remove(displayNameKey);
    } else {
      await prefs.setString(displayNameKey, displayName);
    }
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(idKey);
    await prefs.remove(emailKey);
    await prefs.remove(displayNameKey);
  }
}
