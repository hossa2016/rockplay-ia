import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/cover_color.dart';

/// 256 píxeles RGBA: [n] de [x] y el resto de [y].
Uint8List _px(Color x, int n, Color y) {
  final out = Uint8List(256 * 4);
  for (var i = 0; i < 256; i++) {
    final c = i < n ? x : y;
    out[i * 4] = (c.r * 255).round();
    out[i * 4 + 1] = (c.g * 255).round();
    out[i * 4 + 2] = (c.b * 255).round();
    out[i * 4 + 3] = 255;
  }
  return out;
}

double _hue(Color c) => HSLColor.fromColor(c).hue;

void main() {
  test('portada gris: sin paleta (el fondo usa los colores de la app)', () {
    expect(
        CoverColor.pickPalette(
            _px(const Color(0xFF808080), 128, const Color(0xFF202020))),
        isNull);
  });

  test('azul y dorado: toma los dos tonos y uno oscuro abajo', () {
    final p = CoverColor.pickPalette(
        _px(const Color(0xFF7FA6D6), 150, const Color(0xFFD9973B)))!;
    // El más vivo (dorado) queda de principal; el azul, de segundo.
    final hues = [_hue(p.a), _hue(p.b)]..sort();
    expect(hues[0], closeTo(_hue(const Color(0xFFD9973B)), 15));
    expect(hues[1], closeTo(_hue(const Color(0xFF7FA6D6)), 15));
    expect(HSLColor.fromColor(p.c).lightness, closeTo(0.20, 0.02));
  });

  test('un solo tono: el segundo es una variante cercana, no otro color', () {
    final p = CoverColor.pickPalette(
        _px(const Color(0xFF2F5F9E), 200, const Color(0xFF000000)))!;
    final d = (_hue(p.b) - _hue(p.a)).abs();
    expect(d, inInclusiveRange(15, 35));
  });

  test('portada apagada (beige): el color principal igual se nota', () {
    final p = CoverColor.pickPalette(
        _px(const Color(0xFFB8A98A), 200, const Color(0xFF6E6650)))!;
    expect(HSLColor.fromColor(p.a).saturation, greaterThanOrEqualTo(0.54));
  });

  test('lerp va de una paleta a otra', () {
    const x = CoverPalette(Color(0xFF000000), Color(0xFF000000), Color(0xFF000000));
    const y = CoverPalette(Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF));
    expect(CoverPalette.lerp(x, y, 0), x);
    expect(CoverPalette.lerp(x, y, 1), y);
  });
}
