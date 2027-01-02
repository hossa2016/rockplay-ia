import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/app_log.dart';

void main() {
  test('el registro tapa claves, códigos y tokens', () {
    const fake = 'AIzaSyA1234567890abcdefghijklmnopqrstu';
    final s = AppLog.clean('clave $fake y gsk_abcdefghijklmnopqrstuv '
        'Bearer abc.def tvly-dev-1234567890abc '
        'código rpk2.eyJ2IjozLCJzIjoiQUJDREVGR0hJSiJ9 '
        'pogo http://192.168.1.5:8080/Zx9aQ2LmN8pR4tYw');
    expect(s.contains(fake), isFalse);
    expect(s.contains('gsk_abcdefghijklmnopqrstuv'), isFalse);
    expect(s.contains('abc.def'), isFalse);
    expect(s.contains('tvly-dev-1234567890abc'), isFalse);
    expect(s.contains('eyJ2IjozLCJzIjoiQUJDREVGR0hJSiJ9'), isFalse);
    expect(s.contains('Zx9aQ2LmN8pR4tYw'), isFalse);
    expect(s.contains('http://192.168.1.5:8080/'), isTrue);
  });

  test('lo normal queda igual', () {
    const t = 'Pausa: la pidió Android · «Plush» (video dQw4w9WgXcQ)';
    expect(AppLog.clean(t), t);
  });
}
