import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Cristal: play y pausa que se funden. Las dos mitades del triángulo se
/// estiran hasta ser las dos barras (y al revés), con un pequeño rebote.
class MeltPlayIcon extends StatelessWidget {
  final bool playing;
  final double size;
  final Color color;
  final Duration duration;
  const MeltPlayIcon(
      {super.key,
      required this.playing,
      required this.size,
      required this.color,
      this.duration = const Duration(milliseconds: 380)});

  @override
  Widget build(BuildContext context) => Semantics(
        label: playing ? 'Pausar' : 'Reproducir',
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: playing ? 1 : 0),
          duration: duration,
          curve: Curves.easeInOutBack,
          builder: (context, t, _) => CustomPaint(
            size: Size.square(size),
            painter: MeltPainter(t, color),
          ),
        ),
      );
}

/// t = 0: play · t = 1: pausa.
class MeltPainter extends CustomPainter {
  final double t;
  final Color color;
  const MeltPainter(this.t, this.color);

  // Mitad izquierda y derecha del triángulo → barra izquierda y derecha.
  static const _playA = [Offset(8, 4), Offset(14, 7.5), Offset(14, 16.5), Offset(8, 20)];
  static const _playB = [Offset(14, 7.5), Offset(20, 12), Offset(20, 12), Offset(14, 16.5)];
  static const _pauseA = [Offset(6.5, 4.5), Offset(10, 4.5), Offset(10, 19.5), Offset(6.5, 19.5)];
  static const _pauseB = [Offset(14, 4.5), Offset(17.5, 4.5), Offset(17.5, 19.5), Offset(14, 19.5)];

  /// Las 4 esquinas de una mitad para un t dado (el rebote puede pasarse
  /// un poco de 0–1: se deja, es lo que da la sensación líquida).
  static List<Offset> shape(List<Offset> a, List<Offset> b, double t) => [
        for (var i = 0; i < 4; i++)
          Offset(lerpDouble(a[i].dx, b[i].dx, t)!, lerpDouble(a[i].dy, b[i].dy, t)!)
      ];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final fill = Paint()..color = color;
    final edge = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.8 * k;
    for (final pts in [shape(_playA, _pauseA, t), shape(_playB, _pauseB, t)]) {
      final p = Path()..addPolygon([for (final o in pts) o * k], true);
      canvas.drawPath(p, fill);
      canvas.drawPath(p, edge);
    }
  }

  @override
  bool shouldRepaint(MeltPainter old) => old.t != t || old.color != color;
}
