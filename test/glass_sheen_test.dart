import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/tilt.dart';
import 'package:rockplay/widgets/liquid_glass.dart';

void main() {
  test('el brillo se corre a la derecha al inclinar a la derecha', () {
    final izq = GlassSheen.gradientFor(-0.4).stops![1];
    final centro = GlassSheen.gradientFor(0).stops![1];
    final der = GlassSheen.gradientFor(0.4).stops![1];
    expect(izq, lessThan(centro));
    expect(der, greaterThan(centro));
    expect(centro, closeTo(0.35, 0.001));
  });

  test('las paradas del degradado quedan dentro de 0–1 y en orden', () {
    for (final x in [-1.0, -0.5, 0.0, 0.5, 1.0]) {
      final s = GlassSheen.gradientFor(x).stops!;
      expect(s.every((v) => v >= 0 && v <= 1), isTrue);
      expect(s[0] <= s[1] && s[1] <= s[2], isTrue);
    }
  });

  test('la inclinación se suaviza (no salta de golpe)', () {
    final v = Tilt.step(0, 1);
    expect(v, greaterThan(0));
    expect(v, lessThan(1));
  });
}
