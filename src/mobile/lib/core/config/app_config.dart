/// Configuración estática de la app.
///
/// Los valores se inyectan en tiempo de compilación con `--dart-define`, por
/// ejemplo:
/// `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8080`.
class AppConfig {
  /// URL base del API Gateway.
  ///
  /// Por defecto apunta a `10.0.2.2`, que es el host visto desde el emulador
  /// Android. En un dispositivo físico hay que pasar la IP de la LAN.
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );
}
