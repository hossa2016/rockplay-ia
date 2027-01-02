import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/bt_resume.dart';

void main() {
  final t0 = DateTime(2027, 1, 1, 12);

  test('vuelve el mismo audífono a tiempo: sigue (una sola vez)', () {
    final l = BtResumeLogic()..noisy('Redmi Buds 5', t0);
    expect(l.back('Otro', t0.add(const Duration(minutes: 1))), isFalse);
    expect(l.back('Redmi Buds 5', t0.add(const Duration(minutes: 4))), isTrue);
    expect(l.back('Redmi Buds 5', t0.add(const Duration(minutes: 4))), isFalse);
  });

  test('pasados 5 minutos ya no sigue', () {
    final l = BtResumeLogic()..noisy('Redmi Buds 5', t0);
    expect(l.back('Redmi Buds 5', t0.add(const Duration(minutes: 6))), isFalse);
    expect(l.waitingFor, isNull);
  });

  test('sin nombre o tras cancelar no espera nada', () {
    final l = BtResumeLogic()..noisy('', t0);
    expect(l.waitingFor, isNull);
    l
      ..noisy('JBL', t0)
      ..clear();
    expect(l.back('JBL', t0), isFalse);
  });

  test('tipos Bluetooth', () {
    expect(BtResume.isBt('bluetoothA2dp'), isTrue);
    expect(BtResume.isBt('bleHeadset'), isTrue);
    expect(BtResume.isBt('wiredHeadset'), isFalse);
  });
}
