import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/screens/log_screen.dart';

void main() {
  test('el reporte manda lo más reciente primero y como máximo 150 líneas', () {
    final lines = [for (var i = 1; i <= 400; i++) 'línea $i'];
    final r = LogScreen.forReport(lines);
    expect(r.length, 150);
    expect(r.first, 'línea 400');
    expect(r.last, 'línea 251');
    expect(LogScreen.forReport(['a', 'b']), ['b', 'a']);
  });
}
