import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/embed_bridge.dart';

void main() {
  Duration d({bool idle = false, bool active = true, bool bg = false}) =>
      EmbedBridge.delayFor(
          idle: idle, active: active, background: bg, fading: false, keepFast: false);

  test('con radio o MP3 el video se consulta una vez por minuto', () {
    expect(d(idle: true), const Duration(seconds: 60));
    expect(d(idle: true, bg: true), const Duration(seconds: 60));
  });

  test('sonando o en pausa sigue como antes', () {
    expect(d(), const Duration(milliseconds: 500));
    expect(d(bg: true), const Duration(seconds: 2));
    expect(d(active: false), const Duration(seconds: 3));
    expect(d(active: false, bg: true), const Duration(seconds: 20));
  });
}
