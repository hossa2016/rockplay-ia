import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/app_log.dart';

void main() {
  test('el registro no guarda los parámetros de las URL', () {
    expect(
        AppLog.clean('falló https://rr3.googlevideo.com/videoplayback?ip=1.2.3.4&x=1 al cargar'),
        'falló https://rr3.googlevideo.com/videoplayback?… al cargar');
    expect(AppLog.clean('sin url'), 'sin url');
  });
}
