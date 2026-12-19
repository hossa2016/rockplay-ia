import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/player/recovery_policy.dart';

/// Reglas del reproductor cuando una canción no suena (paso 5 del plan).
void main() {
  group('Versiones alternativas de una canción bloqueada', () {
    test('prueba 4 búsquedas en orden y luego se rinde', () {
      final r = RecoveryPolicy();
      expect(r.nextAltSuffix(3), 'topic');
      expect(r.nextAltSuffix(3), 'official audio');
      expect(r.nextAltSuffix(3), 'lyrics');
      expect(r.nextAltSuffix(3), 'audio');
      expect(r.nextAltSuffix(3), isNull);
      expect(r.nextAltSuffix(3), isNull);
    });

    test('cada canción lleva su propia cuenta', () {
      final r = RecoveryPolicy();
      expect(r.nextAltSuffix(0), 'topic');
      expect(r.nextAltSuffix(1), 'topic');
      expect(r.nextAltSuffix(0), 'official audio');
    });

    test('al volver a cargar la canción, los intentos empiezan de cero', () {
      final r = RecoveryPolicy();
      for (var i = 0; i < 5; i++) {
        r.nextAltSuffix(2);
      }
      expect(r.nextAltSuffix(2), isNull);
      r.forgetTries(2);
      expect(r.nextAltSuffix(2), 'topic');
    });
  });

  group('Saltos seguidos de canciones bloqueadas', () {
    test('se detiene a la cuarta seguida y vuelve a contar', () {
      final r = RecoveryPolicy();
      expect(r.skippedBlocked(), isFalse);
      expect(r.skippedBlocked(), isFalse);
      expect(r.skippedBlocked(), isFalse);
      expect(r.skippedBlocked(), isTrue);
      expect(r.chainSkips, 0);
      expect(r.skippedBlocked(), isFalse);
    });

    test('si algo suena, la cuenta vuelve a cero', () {
      final r = RecoveryPolicy();
      r.skippedBlocked();
      r.skippedBlocked();
      r.skippedBlocked();
      r.played();
      expect(r.chainSkips, 0);
      expect(r.skippedBlocked(), isFalse);
    });
  });

  group('Canciones que no se encuentran en YouTube', () {
    test('salta hasta 2 y a la tercera se detiene', () {
      final r = RecoveryPolicy();
      expect(r.embedNotFound(index: 0, length: 10), isTrue);
      expect(r.embedNotFound(index: 1, length: 10), isTrue);
      expect(r.embedNotFound(index: 2, length: 10), isFalse);
    });

    test('en la última canción de la cola no hay a dónde saltar', () {
      final r = RecoveryPolicy();
      expect(r.embedNotFound(index: 4, length: 5), isFalse);
    });

    test('encontrar una o tocar ▶ reinicia la cuenta', () {
      final r = RecoveryPolicy();
      r.embedNotFound(index: 0, length: 10);
      r.embedNotFound(index: 1, length: 10);
      r.resetEmbedFailures();
      expect(r.embedFails, 0);
      expect(r.embedNotFound(index: 2, length: 10), isTrue);
    });
  });

  group('Fallos al cargar un archivo o enlace', () {
    test('con un fallo pasa a la siguiente; con dos se detiene', () {
      expect(
          RecoveryPolicy.continueAfterLoadFailure(
              fails: 1, index: 0, length: 3),
          isTrue);
      expect(
          RecoveryPolicy.continueAfterLoadFailure(
              fails: 2, index: 0, length: 3),
          isFalse);
      expect(RecoveryPolicy.tooManyLoadFailures(1), isFalse);
      expect(RecoveryPolicy.tooManyLoadFailures(2), isTrue);
    });

    test('en la última canción no continúa aunque sea el primer fallo', () {
      expect(
          RecoveryPolicy.continueAfterLoadFailure(
              fails: 1, index: 2, length: 3),
          isFalse);
    });
  });
}
