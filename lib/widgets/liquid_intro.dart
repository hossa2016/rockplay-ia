import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../services/music_mode.dart';
import '../theme/app_theme.dart';
import 'liquid_glass.dart';
import 'rock_decor.dart';
import '../services/app_log.dart';

/// Animación de arranque «cristal líquido»: cae una gota, se abre en ondas,
/// florece el color, la gota se vuelve una lente de vidrio con el logo,
/// aparece el nombre letra por letra y todo vuela hacia Inicio.
///
/// [anim] va de 0 a 1 en [seconds] segundos (lo maneja quien la muestra).
class LiquidIntro extends StatelessWidget {
  final Animation<double> anim;
  const LiquidIntro({super.key, required this.anim});

  /// Línea de tiempo de diseño (los segundos de abajo). Se reproduce más
  /// rápido: dura [duration] en pantalla.
  static const double seconds = 3.2;
  static const Duration duration = Duration(milliseconds: 1900);

  static double _seg(double s, double a, double b) =>
      ((s - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final brand = MusicModeService.profile.brandCaps;
    final tagline = MusicModeService.profile.tagline;
    return AnimatedBuilder(
      animation: anim,
      builder: (context, _) {
        final s = anim.value * seconds;
        final cx = size.width / 2;
        final cy = size.height * 0.42;

        // Fondo: el color florece desde el centro.
        final bloom = Curves.easeOutCubic.transform(_seg(s, 0.6, 1.7));
        // Salida: todo se desvanece sobre Inicio.
        final fade = Curves.easeIn.transform(_seg(s, 2.75, 3.2));

        // Gota: cae (0–0,55 s), se aplasta y desaparece (0,55–0,72 s).
        final fall = Curves.easeInQuad.transform(_seg(s, 0, 0.55));
        final dropY = lerpDouble(-cy - 40, 0, fall)!;
        final squash = _seg(s, 0.55, 0.72);
        final dropSx = squash < 0.5 ? 0.75 + squash * 1.6 : 1.55 * (1 - squash) * 2;
        final dropSy = squash < 0.5 ? 1.3 - squash * 1.2 : 0.7 * (1 - squash) * 2;

        // Lente de vidrio: crece con rebote (0,85–1,65 s).
        final lensIn = Curves.easeOutBack.transform(_seg(s, 0.85, 1.65));
        final lensR = lerpDouble(66, 34, _seg(s, 0.85, 1.65))!;
        // Hacia el final, la lente pierde el vidrio y queda solo la púa.
        final glassOut = _seg(s, 2.55, 2.9);
        // Logo: entra girando (1,15–1,7 s).
        final logo = Curves.easeOutBack.transform(_seg(s, 1.15, 1.7));
        // Brillo que cruza la lente (1,5–2,1 s).
        final sheen = _seg(s, 1.5, 2.1);
        // La lente vuela hacia el logo de la cabecera (2,55–3,1 s).
        final fly = Curves.easeInOutCubic.transform(_seg(s, 2.55, 3.1));
        // Destino: el logo real de la cabecera. Si no está (primer
        // arranque, otra pantalla), la lente no vuela: se desvanece.
        Offset? target;
        try {
          final box = introLogoTarget.currentContext?.findRenderObject();
          if (box is RenderBox && box.hasSize && box.attached) {
            target = box.localToGlobal(box.size.center(Offset.zero));
          }
        } catch (e) { AppLog.w('liquid_intro', e); }
        final flyOffset = target == null
            ? Offset.zero
            : Offset((target.dx - cx) * fly, (target.dy - cy) * fly);
        // Escala final: el logo de 66 queda del tamaño del de la cabecera (26).
        final endScale = target == null ? 0.8 : 26 / 66;
        // Nombre y lema se van hacia arriba (2,45–2,8 s).
        final wordOut = Curves.easeIn.transform(_seg(s, 2.45, 2.8));

        // Material transparente: da estilo de texto (sin subrayado amarillo).
        return Material(
          type: MaterialType.transparency,
          child: Opacity(
          opacity: 1 - fade,
          child: Stack(children: [
            Positioned.fill(
              child: CustomPaint(
                painter: LiquidBlobsPainter(
                  phase: s / 24,
                  bloom: bloom,
                  a: context.palette.red,
                  b: context.palette.amber,
                  c: context.palette.redDeep,
                  bg: context.palette.bg,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _RipplePainter(
                    s: s, center: Offset(cx, cy), accent: context.palette.red),
              ),
            ),
            if (s < 0.72)
              Positioned(
                left: cx - 12,
                top: cy - 16 + dropY,
                child: Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.diagonal3Values(
                      math.max(dropSx, 0), math.max(dropSy, 0), 1),
                  child: Container(
                    width: 24,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: const Alignment(-0.3, -0.4),
                        colors: [
                          Colors.white,
                          Colors.white.withValues(alpha: 0.35),
                          Colors.white.withValues(alpha: 0.08),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.white.withValues(alpha: 0.45),
                            blurRadius: 20),
                      ],
                    ),
                  ),
                ),
              ),
            if (s >= 0.85)
              Positioned(
                left: cx - 66,
                top: cy - 66,
                child: Transform.translate(
                  offset: flyOffset,
                  child: Transform.scale(
                    scale: math.max(lensIn, 0) *
                        lerpDouble(1, endScale, fly)!,
                    child: SizedBox(
                      width: 132,
                      height: 132,
                      // Vidrio pintado, sin desenfoque real: la intro no
                      // debe competir con la carga de Inicio.
                      child: _Lens(
                        radius: lensR,
                        glass: 1 - glassOut,
                        child: SizedBox.expand(
                          child: Stack(children: [
                            Center(
                              child: Opacity(
                                opacity: logo.clamp(0.0, 1.0),
                                child: Transform.rotate(
                                  angle: (1 - logo) * -0.45,
                                  child: Transform.scale(
                                    scale: 0.4 + 0.6 * logo,
                                    child: const PickLogo(size: 66),
                                  ),
                                ),
                              ),
                            ),
                            if (sheen > 0 && sheen < 1)
                              Positioned(
                                left: lerpDouble(-70, 170, sheen),
                                top: -40,
                                child: Transform.rotate(
                                  angle: 0.35,
                                  child: Container(
                                    width: 40,
                                    height: 220,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [
                                        Colors.white.withValues(alpha: 0),
                                        Colors.white.withValues(alpha: 0.5),
                                        Colors.white.withValues(alpha: 0),
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              top: cy + 96,
              child: Opacity(
                opacity: 1 - wordOut,
                child: Transform.translate(
                  offset: Offset(0, -24 * wordOut),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < brand.length; i++)
                              _letter(context, brand[i],
                                  _seg(s, 1.7 + i * 0.07, 2.2 + i * 0.07)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: _seg(s, 2.1, 2.45),
                      child: Text(
                        tagline,
                        style: TextStyle(
                          fontSize: AppType.bodySm,
                          letterSpacing: 3,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ]),
        ));
      },
    );
  }

  /// Una letra que sube y pasa de borrosa a nítida.
  Widget _letter(BuildContext context, String c, double t) {
    final e = Curves.easeOutCubic.transform(t);
    final blur = (1 - e) * 6;
    return Opacity(
      opacity: e,
      child: Transform.translate(
        offset: Offset(0, 26 * (1 - e)),
        child: ImageFiltered(
          enabled: blur > 0.1,
          imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(c,
                style: context.type.oswald(44, height: 1).copyWith(
                    fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}

/// Ondas que salen donde cae la gota.
class _RipplePainter extends CustomPainter {
  final double s;
  final Offset center;
  final Color accent;
  _RipplePainter({required this.s, required this.center, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    const starts = [0.55, 0.7, 0.85];
    for (var i = 0; i < starts.length; i++) {
      final t = ((s - starts[i]) / 1.0).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      final e = Curves.easeOutCubic.transform(t);
      final col = i == 2 ? accent : Colors.white;
      canvas.drawCircle(
        center,
        12 + 230 * e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = col.withValues(alpha: 0.8 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_RipplePainter o) => o.s != s;
}


/// El logo de la cabecera de Inicio: destino del vuelo final de la intro.
final GlobalKey introLogoTarget = GlobalKey(debugLabel: 'introLogo');

/// Lente de vidrio pintada (degradado, borde claro y brillo), sin
/// BackdropFilter. [glass] de 1 a 0 la desvanece y deja solo el contenido.
class _Lens extends StatelessWidget {
  final double radius;
  final double glass;
  final Widget child;
  const _Lens({required this.radius, required this.glass, required this.child});

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    final g = glass.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: br,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.26 * g),
              Colors.white.withValues(alpha: 0.06 * g),
            ],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.35 * g)),
        ),
        child: child,
      ),
    );
  }
}
