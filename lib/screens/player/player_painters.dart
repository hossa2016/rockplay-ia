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
