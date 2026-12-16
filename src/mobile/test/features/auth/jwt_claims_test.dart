import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/features/auth/domain/jwt_claims.dart';

import 'support/auth_fakes.dart';

void main() {
  group('JwtClaims', () {
    test('decodifica exp, sub y email', () {
      final expiresAt = DateTime.utc(2026, 12, 16, 20);
      final claims = JwtClaims.decode(
        fakeJwt(expiresAt: expiresAt, subject: '42', email: 'demo@sdcc.local'),
      );

      expect(claims, isNotNull);
      expect(claims!.expiresAt, expiresAt);
      expect(claims.subject, '42');
      expect(claims.email, 'demo@sdcc.local');
    });

    test('isExpired compara contra ahora en UTC', () {
      final claims = JwtClaims.decode(
        fakeJwt(expiresAt: DateTime.utc(2026, 12, 16, 20)),
      )!;

      expect(claims.isExpired(DateTime.utc(2026, 12, 16, 19, 59)), isFalse);
      expect(claims.isExpired(DateTime.utc(2026, 12, 16, 20)), isTrue);
      expect(claims.isExpired(DateTime.utc(2026, 12, 16, 21)), isTrue);
    });

    test('toUser usa el correo como nombre visible', () {
      final user = JwtClaims.decode(
        fakeJwt(
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
          subject: '9',
          email: 'demo@sdcc.local',
        ),
      )!.toUser();

      expect(user.id, '9');
      expect(user.email, 'demo@sdcc.local');
      expect(user.name, 'demo@sdcc.local');
    });

    test('tokens ilegibles devuelven null', () {
      expect(JwtClaims.decode('sin-puntos'), isNull);
      expect(JwtClaims.decode('a.b.c'), isNull);
      expect(JwtClaims.decode('a.%%%.c'), isNull);
    });
  });
}
