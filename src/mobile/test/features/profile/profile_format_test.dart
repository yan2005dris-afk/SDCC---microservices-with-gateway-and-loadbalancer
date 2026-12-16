import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/features/profile/presentation/profile_format.dart';

void main() {
  group('formatSyncTimestamp', () {
    test('sin marca devuelve Nunca', () {
      expect(formatSyncTimestamp(null), 'Nunca');
    });

    test('formatea en local con dos dígitos', () {
      expect(
        formatSyncTimestamp(DateTime(2026, 1, 2, 3, 4)),
        '02/01/2026 03:04',
      );
    });
  });

  group('pendingOperationsLabel', () {
    test('distingue vacío, singular y plural', () {
      expect(pendingOperationsLabel(0), 'Sin operaciones pendientes');
      expect(pendingOperationsLabel(1), '1 operación pendiente');
      expect(pendingOperationsLabel(3), '3 operaciones pendientes');
    });
  });
}
