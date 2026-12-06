import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Manchas de color suaves (estilo Cristal). Se pintan con degradados
/// radiales, que cuestan mucho menos que un desenfoque real.
class LiquidBlobsPainter extends CustomPainter {
  /// Fase de la deriva (0..1, se repite).
  final double phase;
  /// Cuánto han crecido las manchas (0 = nada, 1 = completas).
  final double bloom;
  final Color a, b, c;
  final Color bg;

  LiquidBlobsPainter({
    required this.phase,
    required this.a,
    required this.b,
    required this.c,
    required this.bg,
    this.bloom = 1,
  });

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = bg);
    if (bloom <= 0) return;
    final p = phase * 2 * math.pi;
    void blob(Color col, double alpha, double cx, double cy, double r,
        double dx, double dy, double k) {
      final center = Offset(
        s.width * cx + math.sin(p * k) * dx,
        s.height * cy + math.cos(p * k * 0.8) * dy,
      );
      final radius = r * s.width * bloom * (1 + 0.08 * math.sin(p * k * 1.3));
      final paint = Paint()
        ..shader = RadialGradient(colors: [
          col.withValues(alpha: alpha),
          col.withValues(alpha: alpha * 0.45),
          col.withValues(alpha: 0),
        ], stops: const [0, 0.45, 1])
            .createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    blob(c, 0.95, 0.15, 0.82, 0.75, 40, 50, 1);
    blob(a, 0.85, 0.12, 0.22, 0.72, 50, 60, 1);
    blob(b, 0.55, 0.85, 0.48, 0.62, 60, 45, 2);
  }

  @override
  bool shouldRepaint(LiquidBlobsPainter o) =>
      o.phase != phase || o.bloom != bloom || o.a != a || o.bg != bg;
}

/// Fondo vivo del estilo Cristal: el color del modo se mueve despacio
/// detrás de todo. Quieto si el sistema pidió reducir animaciones.
class LiquidBackdrop extends StatefulWidget {
  const LiquidBackdrop({super.key});

  @override
  State<LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<LiquidBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 24));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: LiquidBlobsPainter(
            phase: _c.value,
            a: AppColors.red,
            b: AppColors.amber,
            c: AppColors.redDeep,
            bg: AppColors.bg,
          ),
        ),
      ),
    );
  }
}

/// Panel de vidrio: desenfoca lo que hay detrás, con borde claro y un
/// brillo arriba, como una lámina de cristal.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final double blur;
  /// Tinte opcional (por ejemplo, el color de la carátula).
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final bool shadow;

  const GlassPanel({
    super.key,
    required this.child,
    this.radius = AppRadius.xl,
    this.blur = 22,
    this.tint,
    this.padding,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    final t = tint ?? Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow: shadow
            ? const [
                BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 28,
                    offset: Offset(0, 12)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: br,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Stack(children: [
            Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: br,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    t.withValues(alpha: tint == null ? 0.16 : 0.30),
                    Colors.white.withValues(alpha: 0.05),
                  ],
                ),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24), width: 1),
              ),
              child: child,
            ),
            // Brillo de la arista superior.
            Positioned(
              top: 0,
              left: radius * 0.6,
              right: radius * 0.6,
              height: 1.4,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.white.withValues(alpha: 0),
                      Colors.white.withValues(alpha: 0.65),
                      Colors.white.withValues(alpha: 0),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
