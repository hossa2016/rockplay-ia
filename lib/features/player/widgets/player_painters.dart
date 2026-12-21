part of '../player_screen.dart';

class _GroovesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color.fromRGBO(255, 255, 255, 0.07);
    for (var f = 0.52; f < 0.98; f += 0.045) {
      canvas.drawCircle(c, r * f, p);
    }
    final shine = Paint()
      ..shader = SweepGradient(colors: const [
        Color.fromRGBO(255, 255, 255, 0.0),
        Color.fromRGBO(255, 255, 255, 0.10),
        Color.fromRGBO(255, 255, 255, 0.0),
        Color.fromRGBO(255, 255, 255, 0.10),
        Color.fromRGBO(255, 255, 255, 0.0),
      ]).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r * 0.98, shine);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}



/// Punto que late (EN VIVO, «Cargando…»). Quieto si se pidió reducir
/// animaciones.
class _PulseDot extends StatefulWidget {
  final Color color;
  final double size;
  const _PulseDot({required this.color, this.size = 6});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration:
              BoxDecoration(shape: BoxShape.circle, color: widget.color),
        ),
      );
}

/// Punto de la barra de progreso con forma de púa (firma de Clásico).
class _PickThumb extends SliderComponentShape {
  const _PickThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(16, 18);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    final c = context.canvas;
    final s = 1 + 0.25 * activationAnimation.value;
    final w = 7.0 * s, h = 9.0 * s;
    final p = Path()
      ..moveTo(center.dx - w, center.dy - h * 0.55)
      ..quadraticBezierTo(center.dx, center.dy - h * 1.15, center.dx + w,
          center.dy - h * 0.55)
      ..quadraticBezierTo(
          center.dx + w * 0.9, center.dy + h * 0.2, center.dx, center.dy + h)
      ..quadraticBezierTo(center.dx - w * 0.9, center.dy + h * 0.2,
          center.dx - w, center.dy - h * 0.55)
      ..close();
    c.drawShadow(p, Colors.black, 2, false);
    c.drawPath(p, Paint()..color = Colors.white);
  }
}

/// Cristal: la barra de progreso es un tubo de vidrio que se llena con el
/// color de la carátula, con una ondita en la punta que se mueve mientras
/// suena (la fase sale del tiempo de la canción: no gasta un temporizador).
class _LiquidTrack extends SliderTrackShape with BaseSliderTrackShape {
  final Color color;
  final double phase;
  const _LiquidTrack(this.color, this.phase);

  static const double tube = 12;

  @override
  void paint(PaintingContext context, Offset offset,
      {required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required Animation<double> enableAnimation,
      required Offset thumbCenter,
      Offset? secondaryOffset,
      bool isEnabled = false,
      bool isDiscrete = false,
      required TextDirection textDirection}) {
    final base = getPreferredRect(
        parentBox: parentBox,
        offset: offset,
        sliderTheme: sliderTheme,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete);
    final r = Rect.fromLTWH(
        base.left, base.center.dy - tube / 2, base.width, tube);
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(tube / 2));
    final c = context.canvas;
    // Tubo vacío.
    c.drawRRect(rr, Paint()..color = Colors.white.withValues(alpha: 0.10));
    c.save();
    c.clipRRect(rr);
    // Líquido hasta la posición, con el borde derecho ondulado.
    final end = thumbCenter.dx.clamp(r.left, r.right);
    if (end > r.left + 1) {
      final light = Color.lerp(color, Colors.white, 0.35)!;
      final p = Path()..moveTo(r.left, r.top);
      p.lineTo(end, r.top);
      for (var y = r.top; y <= r.bottom; y += 1) {
        p.lineTo(end + 2.5 * math.sin(phase + (y - r.top) / tube * math.pi * 2),
            y);
      }
      p
        ..lineTo(r.left, r.bottom)
        ..close();
      c.drawPath(
          p,
          Paint()
            ..shader = LinearGradient(colors: [color, light])
                .createShader(Rect.fromLTRB(r.left, r.top, end + 3, r.bottom)));
      // Reflejo arriba del líquido.
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTRB(r.left + 5, r.top + 2, end - 3, r.top + 4.5),
              const Radius.circular(2)),
          Paint()..color = Colors.white.withValues(alpha: 0.40));
    }
    c.restore();
    // Borde del vidrio.
    c.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.28));
  }
}

/// Barra de progreso ondulada (Material 3 Expressive): la parte ya
/// escuchada es una onda que avanza mientras suena; la que falta, una
/// línea fina. [amp] va de 0 (recta, en pausa) a 1 (onda completa).
class _WavyTrack extends SliderTrackShape with BaseSliderTrackShape {
  final double amp;
  final double phase;
  const _WavyTrack(this.amp, this.phase);

  @override
  void paint(PaintingContext context, Offset offset,
      {required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required Animation<double> enableAnimation,
      required Offset thumbCenter,
      Offset? secondaryOffset,
      bool isEnabled = false,
      bool isDiscrete = false,
      required TextDirection textDirection}) {
    final r = getPreferredRect(
        parentBox: parentBox,
        offset: offset,
        sliderTheme: sliderTheme,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete);
    final c = context.canvas;
    final y = r.center.dy;
    final end = thumbCenter.dx.clamp(r.left, r.right).toDouble();
    final active = Paint()
      ..color = sliderTheme.activeTrackColor ?? Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final rest = Paint()
      ..color = sliderTheme.inactiveTrackColor ?? Colors.white24
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    // Lo que falta: recta, con un pequeño espacio después del punto.
    if (r.right > end + 8) c.drawLine(Offset(end + 8, y), Offset(r.right, y), rest);
    if (end <= r.left + 1) return;
    // Lo escuchado: onda de 3 px de alto y 28 px de largo.
    const h = 3.0, len = 28.0;
    final p = Path()..moveTo(r.left, y);
    for (var x = r.left; x <= end; x += 1.5) {
      p.lineTo(x, y + amp * h * math.sin((x - r.left) / len * math.pi * 2 - phase));
    }
    c.drawPath(p, active);
  }
}
