import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/widgets/melt_play_icon.dart';

void main() {
  test('t=0 es el triángulo de play y t=1 las barras de pausa', () {
    final a0 = MeltPainter.shape(
        const [Offset(8, 4), Offset(14, 7.5), Offset(14, 16.5), Offset(8, 20)],
        const [Offset(6.5, 4.5), Offset(10, 4.5), Offset(10, 19.5), Offset(6.5, 19.5)],
        0);
    expect(a0.first, const Offset(8, 4));
    final a1 = MeltPainter.shape(
        const [Offset(8, 4), Offset(14, 7.5), Offset(14, 16.5), Offset(8, 20)],
        const [Offset(6.5, 4.5), Offset(10, 4.5), Offset(10, 19.5), Offset(6.5, 19.5)],
        1);
    expect(a1[2], const Offset(10, 19.5));
  });
}
