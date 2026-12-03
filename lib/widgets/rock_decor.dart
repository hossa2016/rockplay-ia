import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/app_style.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';

/// Púa de guitarra con rayo: logo de RockPlay.
class PickLogo extends StatelessWidget {
  final double size;
  const PickLogo({super.key, this.size = 46});

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size),
      painter: MusicModeService.general ? _PulsePainter() : _PickPainter());
}

/// Logo de Pulso (se dibuja igual en cualquier modo).
class PulseLogo extends StatelessWidget {
  final double size;
  const PulseLogo({super.key, this.size = 36});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _PulsePainter());
}

/// Logo de Pulso: cuadro redondeado violeta→cian con una línea de pulso.
class _PulsePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final r = RRect.fromRectAndRadius(
        Offset.zero & s, Radius.circular(w * 0.30));
    canvas.drawRRect(
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF6A4CF0), Color(0xFF2EC5D3)],
          ).createShader(Offset.zero & s));
    final line = Path()
      ..moveTo(w * 0.14, h * 0.52)
      ..lineTo(w * 0.30, h * 0.52)
      ..lineTo(w * 0.40, h * 0.26)
      ..lineTo(w * 0.56, h * 0.80)
      ..lineTo(w * 0.66, h * 0.52)
      ..lineTo(w * 0.86, h * 0.52);
    canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.085
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PickPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final path = Path()
      ..moveTo(w * 0.16, h * 0.14)
      ..quadraticBezierTo(w * 0.50, h * 0.04, w * 0.84, h * 0.14)
      ..quadraticBezierTo(w * 0.96, h * 0.20, w * 0.88, h * 0.40)
      ..quadraticBezierTo(w * 0.74, h * 0.80, w * 0.54, h * 0.95)
      ..quadraticBezierTo(w * 0.50, h * 0.98, w * 0.46, h * 0.95)
      ..quadraticBezierTo(w * 0.26, h * 0.80, w * 0.12, h * 0.40)
      ..quadraticBezierTo(w * 0.04, h * 0.20, w * 0.16, h * 0.14)
      ..close();
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.red, AppColors.amber],
      ).createShader(Offset.zero & s);
    canvas.drawPath(path, paint);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.025
          ..color = AppLook.minimal
              ? const Color.fromRGBO(255, 255, 255, 0.35)
              : const Color.fromRGBO(255, 226, 170, 0.6));
    final bolt = Path()
      ..moveTo(w * 0.56, h * 0.20)
      ..lineTo(w * 0.34, h * 0.52)
      ..lineTo(w * 0.48, h * 0.52)
      ..lineTo(w * 0.42, h * 0.78)
      ..lineTo(w * 0.66, h * 0.44)
      ..lineTo(w * 0.52, h * 0.44)
      ..close();
    canvas.drawPath(bolt, Paint()..color = const Color(0xFF0E0C10));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Patrón de púas pequeñas (decoración de tarjetas).
class PickPatternPainter extends CustomPainter {
  final Color color;
  const PickPatternPainter(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = color;
    const step = 34.0;
    var row = 0;
    for (double y = -8; y < s.height + step; y += step) {
      final off = (row % 2) * (step / 2);
      for (double x = -8 + off; x < s.width + step; x += step) {
        final t = Path()
          ..moveTo(x - 5, y - 5)
          ..lineTo(x + 5, y - 5)
          ..lineTo(x, y + 7)
          ..close();
        canvas.drawPath(t, p);
      }
      row++;
    }
  }

  @override
  bool shouldRepaint(covariant PickPatternPainter old) => old.color != color;
}

/// Ondas de sonido (decoración de banners).
class WavesPainter extends CustomPainter {
  final Color color;
  const WavesPainter(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = color;
    const bw = 5.0, gap = 5.0;
    final n = (s.width / (bw + gap)).floor();
    for (var i = 0; i < n; i++) {
      final f = (math.sin(i * 0.55) + math.sin(i * 0.23 + 1.3) + 2) / 4;
      final bh = s.height * (0.15 + 0.7 * f);
      final x = i * (bw + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, (s.height - bh) / 2, bw, bh),
            const Radius.circular(AppRadius.xs)),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant WavesPainter old) => old.color != color;
}


/// Casete (estilo Amplificador): dos carretes y la ventana de la cinta.
class CassettePainter extends CustomPainter {
  final Color color;
  const CassettePainter(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final fill = Paint()..color = color.withValues(alpha: 0.25);
    final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(1, 1, s.width - 2, s.height - 2),
        const Radius.circular(10));
    canvas.drawRRect(body, line);
    final win = RRect.fromRectAndRadius(
        Rect.fromLTWH(s.width * 0.18, s.height * 0.28, s.width * 0.64,
            s.height * 0.40),
        Radius.circular(s.height * 0.2));
    canvas.drawRRect(win, fill);
    canvas.drawRRect(win, line);
    final r = s.height * 0.13;
    for (final cx in [s.width * 0.33, s.width * 0.67]) {
      final c = Offset(cx, s.height * 0.48);
      canvas.drawCircle(c, r, line);
      for (var k = 0; k < 6; k++) {
        final a = k * math.pi / 3;
        canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * r * 0.35,
            c + Offset(math.cos(a), math.sin(a)) * r * 0.85, line);
      }
    }
    // Trapecio inferior del casete.
    final path = Path()
      ..moveTo(s.width * 0.22, s.height - 1)
      ..lineTo(s.width * 0.28, s.height * 0.80)
      ..lineTo(s.width * 0.72, s.height * 0.80)
      ..lineTo(s.width * 0.78, s.height - 1);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant CassettePainter old) => old.color != color;
}

/// Brazo del tocadiscos (estilo Amplificador), sobre el disco que gira.
class TonearmPainter extends CustomPainter {
  final Color color;
  const TonearmPainter(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final pivot = Offset(w * 0.97, w * 0.05);
    final elbow = Offset(w * 0.90, w * 0.52);
    final tip = Offset(w * 0.74, w * 0.70);
    final arm = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.022;
    canvas.drawLine(pivot, elbow, arm);
    canvas.drawLine(elbow, tip, arm);
    final solid = Paint()..color = color;
    canvas.drawCircle(pivot, w * 0.05, solid);
    canvas.drawCircle(pivot, w * 0.022, Paint()..color = const Color(0xFF15120F));
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(0.85);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: w * 0.05, height: w * 0.09),
            Radius.circular(w * 0.01)),
        solid);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant TonearmPainter old) => old.color != color;
}

/// Textura de tolex (el forro de los amplificadores), muy sutil. Solo en el
/// estilo Amplificador y solo en una o dos zonas.
class TolexTexture extends StatelessWidget {
  const TolexTexture({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(painter: _TolexPainter(), size: Size.infinite);
}

class _TolexPainter extends CustomPainter {
  const _TolexPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color.fromRGBO(255, 255, 255, 0.025)
      ..strokeWidth = 1;
    for (var x = -s.height; x < s.width; x += 5) {
      canvas.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Vúmetro de aguja (firma del estilo Amplificador). No finge leer el
/// audio: la aguja sube al sonar y baja al pausar.
class VuMeter extends StatelessWidget {
  final bool on;
  const VuMeter({super.key, required this.on});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: on ? 'Sonando' : 'En pausa',
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: on ? 0.72 : 0.06),
        duration: AppMotion.of(context, const Duration(milliseconds: 900)),
        curve: Curves.easeOutBack,
        builder: (context, v, _) => CustomPaint(
          size: const Size(132, 52),
          // Cara crema y aguja oscura (antes naranja sobre dorado: 1:1).
          painter: _VuPainter(v, const Color(0xFFEADBB4), AppColors.red),
        ),
      ),
    );
  }
}

class _VuPainter extends CustomPainter {
  final double v;
  final Color face, needle;
  const _VuPainter(this.v, this.face, this.needle);

  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(
        Offset.zero & s, const Radius.circular(6));
    canvas.drawRRect(r, Paint()..color = face.withValues(alpha: 0.92));
    final pivot = Offset(s.width / 2, s.height + 10);
    final arc = Paint()
      ..color = const Color(0xFF1A140C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rad = s.height * 0.95;
    canvas.drawArc(Rect.fromCircle(center: pivot, radius: rad), -2.4, 1.68,
        false, arc);
    // Zona roja al final de la escala.
    canvas.drawArc(Rect.fromCircle(center: pivot, radius: rad), -1.05, 0.33,
        false, arc..color = needle..strokeWidth = 3);
    for (var i = 0; i <= 8; i++) {
      final a = -2.4 + 1.68 * i / 8;
      final o = pivot + Offset(math.cos(a), math.sin(a)) * rad;
      final o2 = pivot + Offset(math.cos(a), math.sin(a)) * (rad - 6);
      canvas.drawLine(o, o2, Paint()..color = const Color(0xFF1A140C)..strokeWidth = 1.2);
    }
    final a = -2.4 + 1.68 * v.clamp(0.0, 1.0);
    final dir = Offset(math.cos(a), math.sin(a));
    // Aguja oscura (contraste alto) con la punta en el naranja del estilo.
    canvas.drawLine(pivot, pivot + dir * (rad + 2),
        Paint()
          ..color = const Color(0xFF1A140C)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round);
    canvas.drawLine(pivot + dir * (rad - 8), pivot + dir * (rad + 2),
        Paint()
          ..color = needle
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _VuPainter old) =>
      old.v != v || old.face != face || old.needle != needle;
}
