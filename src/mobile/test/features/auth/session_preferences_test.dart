import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sdcc_mobile/features/auth/data/session_preferences.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';

/// Pruebas de los datos no sensibles de la última sesión: son los que permiten
/// mostrar el usuario correcto al restaurar la sesión sin red.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  const user = AuthUser(
    id: '7',
    email: 'demo@sdcc.local',
    displayName: 'Usuario Demo',
  );

  test('sin datos guardados no hay usuario ni correo', () async {
    final preferences = SharedPreferencesSessionPreferences();

    expect(await preferences.readUser(), isNull);
    expect(await preferences.readEmail(), isNull);
  });

  test('guarda el usuario y lo recupera tras reiniciar la app', () async {
    await SharedPreferencesSessionPreferences().saveUser(user);

    // Otra instancia simula un reinicio: lee lo persistido.
    final restored = await SharedPreferencesSessionPreferences().readUser();

    expect(restored, user);
    expect(
      await SharedPreferencesSessionPreferences().readEmail(),
      'demo@sdcc.local',
    );
  });

  test('un correo vacío cuenta como sesión no guardada', () async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSessionPreferences.emailKey: '',
    });

    expect(await SharedPreferencesSessionPreferences().readUser(), isNull);
  });

  test('un displayName vacío borra el nombre anterior', () async {
    final preferences = SharedPreferencesSessionPreferences();
    await preferences.saveUser(user);

    await preferences.saveUser(
      const AuthUser(id: '7', email: 'demo@sdcc.local', displayName: ''),
    );

    expect((await preferences.readUser())?.displayName, isNull);
  });

  test('clear borra el usuario guardado', () async {
    final preferences = SharedPreferencesSessionPreferences();
    await preferences.saveUser(user);

    await preferences.clear();

    expect(await preferences.readUser(), isNull);
    expect(await preferences.readEmail(), isNull);
  });
}
