import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';

/// Pruebas del token de sesión contra el canal del plugin de almacenamiento
/// seguro, simulado en memoria: sin dispositivo ni Keystore real.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late Map<String, String> values;

  setUp(() {
    values = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final arguments = (call.arguments as Map).cast<String, Object?>();
      switch (call.method) {
        case 'read':
          return values[arguments['key']];
        case 'write':
          values[arguments['key'] as String] = arguments['value'] as String;
          return null;
        case 'delete':
          values.remove(arguments['key']);
          return null;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('guarda el token en la clave segura y lo recupera', () async {
    final store = SecureTokenStore();

    await store.write('jwt-123');

    expect(values, {SecureTokenStore.tokenKey: 'jwt-123'});
    expect(await store.read(), 'jwt-123');
  });

  test('un token vacío se lee como ausencia de sesión', () async {
    values[SecureTokenStore.tokenKey] = '';

    expect(await SecureTokenStore().read(), isNull);
  });

  test('clear borra el token guardado', () async {
    final store = SecureTokenStore();
    await store.write('jwt-123');

    await store.clear();

    expect(values, isEmpty);
    expect(await store.read(), isNull);
  });
}
