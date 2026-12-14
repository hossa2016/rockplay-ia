import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/update_check.dart';

void main() {
  test('lee la compilación del título de la versión', () {
    expect(UpdateCheck.buildIn('RockPlay IA v2.0.0 (compilación 255)'), 255);
    expect(UpdateCheck.buildIn('RockPlay IA v2.0.0 (compilacion 7)'), 7);
    expect(UpdateCheck.buildIn('Sin número'), isNull);
  });

  test('avisa solo si es más nueva y no se cerró ese aviso', () {
    expect(UpdateCheck.toShow(latest: 256, installed: 255), 256);
    expect(UpdateCheck.toShow(latest: 255, installed: 255), isNull);
    expect(UpdateCheck.toShow(latest: null, installed: 255), isNull);
    expect(UpdateCheck.toShow(latest: 256, installed: 255, closed: 256), isNull);
    expect(UpdateCheck.toShow(latest: 257, installed: 255, closed: 256), 257);
  });
}
