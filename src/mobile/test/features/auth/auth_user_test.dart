import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';

void main() {
  test('name usa el displayName recortado', () {
    const user = AuthUser(
      id: '1',
      email: 'demo@sdcc.local',
      displayName: '  Demo  ',
    );

    expect(user.name, 'Demo');
  });

  test('name cae al correo si no hay displayName', () {
    const user = AuthUser(id: '1', email: 'demo@sdcc.local');

    expect(user.name, 'demo@sdcc.local');
  });

  test('fromJson normaliza el id numérico y recorta los textos', () {
    final user = AuthUser.fromJson({
      'id': 7,
      'email': '  demo@sdcc.local ',
      'displayName': ' Demo ',
    });

    expect(user.id, '7');
    expect(user.email, 'demo@sdcc.local');
    expect(user.displayName, 'Demo');
  });

  test('fromJson tolera campos ausentes', () {
    final user = AuthUser.fromJson(const {});

    expect(user.id, '');
    expect(user.email, '');
    expect(user.name, '');
    expect(user.displayName, isNull);
  });

  test('toJson y fromJson reconstruyen el mismo usuario', () {
    const user = AuthUser(
      id: '7',
      email: 'demo@sdcc.local',
      displayName: 'Demo',
    );

    expect(AuthUser.fromJson(user.toJson()), user);
  });

  test('dos usuarios con los mismos datos son iguales', () {
    const first = AuthUser(id: '1', email: 'a@b.c', displayName: 'A');
    const second = AuthUser(id: '1', email: 'a@b.c', displayName: 'A');
    const other = AuthUser(id: '2', email: 'a@b.c', displayName: 'A');

    expect(first, second);
    expect(first.hashCode, second.hashCode);
    expect(first == other, isFalse);
  });
}
