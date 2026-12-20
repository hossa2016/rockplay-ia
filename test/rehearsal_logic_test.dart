import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/rehearsal/rehearsal_sheet.dart';

void main() {
  test('tiempo, tono y etiqueta de semitonos', () {
    expect(RehearsalLogic.time(null), '--:--');
    expect(RehearsalLogic.time(const Duration(seconds: 65)), '1:05');
    expect(RehearsalLogic.semiLabel(0.2), 'Original');
    expect(RehearsalLogic.semiLabel(2), '+2 st');
    expect(RehearsalLogic.semiLabel(-3), '-3 st');
    expect(RehearsalLogic.pitch(0), 1);
    expect(RehearsalLogic.pitch(12), closeTo(2, 1e-9));
    expect(RehearsalLogic.pitch(-12), closeTo(0.5, 1e-9));
  });

  test('el BPM de la IA solo si no lo ajustaste', () {
    expect(RehearsalLogic.bpm({'bpm': 128}, 100), 128);
    expect(RehearsalLogic.bpm({'bpm': 128}, 90), 90);
    expect(RehearsalLogic.bpm({'bpm': 300}, 100), 100);
    expect(RehearsalLogic.bpm(null, 100), 100);
  });
}
