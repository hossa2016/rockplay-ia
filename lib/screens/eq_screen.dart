import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/eq_service.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/app_button.dart';

/// Ecualizador de 10 bandas con preajustes de rock y sugerencia del asistente.
class EqScreen extends StatefulWidget {
  const EqScreen({super.key});

  @override
  State<EqScreen> createState() => _EqScreenState();
}

class _EqScreenState extends State<EqScreen> {
  final EqService eq = EqService.instance;

  Color get rockRed => context.palette.redBtn;

  @override
  void initState() {
    super.initState();
    eq.addListener(_up);
    // Sin sugerencia, o una que no es de este modo: se pide de nuevo.
    final sg = eq.suggestion;
    if ((sg == null || !EqService.visible.contains(sg.preset)) && !eq.suggesting) {
      eq.suggestCurrent();
    }
  }

  @override
  void dispose() {
    eq.removeListener(_up);
    super.dispose();
  }

  void _up() {
    if (mounted) setState(() {});
  }

  String get _statusText {
    switch (eq.embedStatus) {
      case 'activo':
        return 'Activo en las canciones de YouTube y en la radio';
      case 'plano':
        return 'Activo y plano: el sonido pasa directo (ahorra batería)';
      case 'apagado':
        return 'Ecualizador apagado';
      case 'esperando':
      case 'sin-video':
      case 'sin-reproductor':
      case '':
        return 'Se aplica cuando empiece a sonar una canción';
      case 'bloqueado':
      case 'sin-webaudio':
        return 'En las canciones de YouTube este celular no lo permite; en la radio sí funciona';
      default:
        return eq.embedStatus.startsWith('error')
            ? 'No se pudo aplicar en YouTube (${eq.embedStatus.substring(6).trim()})'
            : eq.embedStatus;
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = eq.enabled;
    return Scaffold(
      backgroundColor: context.palette.bg,
      appBar: AppBar(title: AppTitle('Ecualizador')),
      // Interruptor abajo, al alcance del pulgar.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Material(
            color: context.palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              side: BorderSide(color: on ? rockRed : context.palette.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              title: Text(on ? 'Ecualizador encendido' : 'Ecualizador apagado',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              value: on,
              activeThumbColor: Colors.white,
              activeTrackColor: rockRed,
              onChanged: (v) {
                HapticFeedback.mediumImpact();
                eq.setEnabled(v);
              },
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _suggestionCard(),
          const SizedBox(height: 8),
          // Un preajuste por audífono o salida.
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            secondary: const Icon(Icons.headphones_rounded),
            title: const Text('Recordar por audífono',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Ahora: ${eq.device}',
                style: TextStyle(color: context.palette.textDim)),
            value: eq.perDevice,
            onChanged: (v) => eq.setPerDevice(v),
          ),
          // Compensa el ruido de alrededor (bus, calle) con el micrófono.
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const Icon(Icons.hearing_rounded),
            title: const Text('Compensar el ruido de alrededor',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                eq.noiseLevel == 0
                    ? 'Escucho 2 segundos y subo graves y presencia. Mejor con audífonos.'
                    : 'Compensación: ${(eq.noiseLevel * 100).round()} %',
                style: TextStyle(color: context.palette.textDim)),
            trailing: eq.noiseLevel == 0
                ? TextButton(
                    onPressed: () async {
                      final m = ScaffoldMessenger.of(context);
                      final db = await eq.measureNoise();
                      m.showSnackBar(SnackBar(
                          content: Text(db == null
                              ? 'No pude usar el micrófono.'
                              : 'Listo: ruido de ${db.round()} dB, compensación ${(eq.noiseLevel * 100).round()} %.')));
                    },
                    child: const Text('Medir'))
                : TextButton(
                    onPressed: eq.clearNoise, child: const Text('Quitar')),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            secondary: const Icon(Icons.autorenew_rounded),
            title: const Text('Medir solo cada 10 minutos',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Con la app abierta y audífonos puestos. El audio no se guarda.',
                style: TextStyle(color: context.palette.textDim)),
            value: eq.autoNoise,
            onChanged: (v) => eq.setAutoNoise(v),
          ),
          const SizedBox(height: 12),
          Text('PREAJUSTES',
              style: TextStyle(fontSize: AppType.caption, letterSpacing: 1.5, fontWeight: FontWeight.w700, color: context.palette.textDim)),
          const SizedBox(height: 6),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final p in EqService.visible)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(p),
                      selected: eq.preset == p,
                      showCheckmark: false,
                      selectedColor: rockRed,
                      backgroundColor: context.palette.surfaceHigh,
                      side: BorderSide(color: eq.preset == p ? rockRed : context.palette.outline),
                      labelStyle: TextStyle(
                          color: eq.preset == p ? Colors.white : context.palette.textDim,
                          fontWeight: FontWeight.w600),
                      onSelected: on
                          ? (_) {
                              HapticFeedback.selectionClick();
                              eq.applyPreset(p);
                            }
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          if (eq.preset == 'Personalizado')
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Personalizado', style: TextStyle(color: context.palette.amber, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 18),
          Opacity(opacity: on ? 1 : 0.4, child: _bands()),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Graves', style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint)),
              Text('Medios', style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint)),
              Text('Agudos', style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint)),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Icon(eq.embedStatus == 'activo' ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  size: 16, color: eq.embedStatus == 'activo' ? context.palette.amber : context.palette.textFaint),
              const SizedBox(width: 8),
              Expanded(child: Text(_statusText, style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint))),
            ],
          ),
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.auto_awesome_outlined, size: 16, color: context.palette.textFaint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Consultas de IA del ecualizador hoy: ${eq.aiToday}. Los artistas conocidos y las canciones repetidas no gastan IA.',
                style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint)),
            ),
          ]),
          const SizedBox(height: 6),
          Text('Si en algún momento el sonido falla, apaga el ecualizador con el interruptor de abajo.',
              style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint)),
        ],
      ),
    );
  }

  Widget _suggestionCard() {
    final s = eq.suggestion;
    final song = eq.currentSong;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        gradient: LinearGradient(colors: [rockRed.withValues(alpha: 0.24), context.palette.amber.withValues(alpha: 0.08)]),
        border: Border.all(color: rockRed.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.auto_awesome_rounded, size: 16, color: context.palette.amber),
            const SizedBox(width: 6),
            Expanded(
              child: Text('SUGERENCIA DEL ASISTENTE',
                  style: TextStyle(fontSize: AppType.caption, letterSpacing: 1.2, color: context.palette.amber, fontWeight: FontWeight.w700)),
            ),
          ]),
          // Fuente (Gemini, Groq, reglas) como chip debajo del título.
          if (s != null && s.source.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: context.palette.outline),
              ),
              child: Text(s.source,
                  style: TextStyle(fontSize: AppType.micro, color: context.palette.textDim)),
            ),
          ],
          const SizedBox(height: 8),
          if (song == null || song.isRadio)
            const Text('Pon una canción y te sugiero el mejor ajuste para ella.',
                style: TextStyle(fontSize: AppType.bodySm, height: 1.4))
          else if (eq.suggesting)
            Row(children: [
              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.amber)),
              SizedBox(width: 10),
              Text('Escuchando la canción…', style: TextStyle(fontSize: AppType.bodySm)),
            ])
          else if (s != null)
            RichText(
              text: TextSpan(style: const TextStyle(fontSize: AppType.bodySm, height: 1.4, color: AppColors.text), children: [
                const TextSpan(text: 'Para '),
                TextSpan(text: song.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' de ${song.artist} te recomiendo '),
                TextSpan(text: s.preset, style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.amber)),
                TextSpan(text: s.reason.isEmpty ? '.' : ': ${s.reason}'),
              ]),
            )
          else
            const Text('Toca "Sugerir" para que el asistente elija el ajuste.', style: TextStyle(fontSize: AppType.bodySm)),
          const SizedBox(height: 10),
          Row(children: [
            AppButton.primary(
              label: s != null ? 'Aplicar' : 'Sugerir',
              onPressed: (song == null || song.isRadio || eq.suggesting || !eq.enabled)
                  ? null
                  : () {
                      if (s != null) {
                        eq.applyPreset(s.preset);
                      } else {
                        eq.suggestCurrent();
                      }
                    },
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Auto en cada canción',
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  style: TextStyle(fontSize: AppType.caption, color: context.palette.textDim)),
            ),
            Switch(
              value: eq.auto,
              activeThumbColor: Colors.white,
              activeTrackColor: rockRed,
              onChanged: eq.enabled ? eq.setAuto : null,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _bands() {
    if (context.look.amp) return _knobs();
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: context.palette.outline),
      ),
      child: SizedBox(
        height: 220,
        child: Stack(
          children: [
            Positioned.fill(
              top: 22,
              bottom: 24,
              child: CustomPaint(painter: _CurvePainter(eq.gains, rockRed)),
            ),
            Row(
              children: [
                for (var i = 0; i < 10; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '${eq.gains[i] > 0 ? '+' : ''}${eq.gains[i].round()}',
                          style: TextStyle(fontSize: AppType.micro, color: context.palette.textDim),
                        ),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                activeTrackColor: rockRed,
                                inactiveTrackColor: context.palette.outline,
                                thumbColor: Colors.white,
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                              ),
                              child: Slider(
                                min: -12,
                                max: 12,
                                divisions: 24,
                                value: eq.gains[i],
                                onChanged: eq.enabled
                                    ? (v) {
                                        if (v != eq.gains[i]) HapticFeedback.selectionClick();
                                        eq.setGain(i, v);
                                      }
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        Text(EqService.labels[i],
                            style: TextStyle(fontSize: AppType.micro, color: context.palette.textDim)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on _EqScreenState {
  /// Amplificador: perillas tipo amplificador en vez de deslizadores.
  Widget _knobs() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: context.palette.outline),
      ),
      child: Column(children: [
        for (final row in const [
          [0, 1, 2, 3, 4],
          [5, 6, 7, 8, 9],
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              for (final i in row)
                Expanded(
                  child: AmpKnob(
                    value: eq.gains[i],
                    label: EqService.labels[i],
                    enabled: eq.enabled,
                    onChanged: (v) {
                      if (v != eq.gains[i]) HapticFeedback.selectionClick();
                      eq.setGain(i, v);
                    },
                  ),
                ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Mantén pulsada una perilla y arrástrala hacia arriba o abajo. Doble toque: 0.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppType.caption, color: context.palette.textFaint)),
        ),
      ]),
    );
  }
}

/// Perilla de amplificador (−12 a +12 dB): se arrastra en vertical; doble
/// toque la deja en 0. El lector de pantalla la maneja como un control
/// deslizante.
class AmpKnob extends StatefulWidget {
  final double value;
  final String label;
  final bool enabled;
  final ValueChanged<double> onChanged;
  const AmpKnob({
    super.key,
    required this.value,
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  @override
  State<AmpKnob> createState() => _AmpKnobState();
}

class _AmpKnobState extends State<AmpKnob> {
  double _start = 0;
  bool _held = false;

  void _set(double v) => widget.onChanged(v.clamp(-12, 12).roundToDouble());

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final txt = '${v > 0 ? '+' : ''}${v.round()}';
    return Semantics(
      slider: true,
      label: 'Banda ${widget.label}',
      value: '$txt decibeles',
      increasedValue: '${(v + 1).clamp(-12, 12).round()} decibeles',
      decreasedValue: '${(v - 1).clamp(-12, 12).round()} decibeles',
      onIncrease: widget.enabled ? () => _set(v + 1) : null,
      onDecrease: widget.enabled ? () => _set(v - 1) : null,
      // Se agarra con una pulsación corta (150 ms) y luego se arrastra: así
      // deslizar sobre las perillas sigue moviendo la página.
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(
                duration: const Duration(milliseconds: 150)),
            (r) => r
              ..onLongPressStart = widget.enabled
                  ? (_) {
                      _start = widget.value;
                      HapticFeedback.selectionClick();
                      setState(() => _held = true);
                    }
                  : null
              ..onLongPressMoveUpdate = widget.enabled
                  ? (d) {
                      // 8 dp de arrastre = 1 dB.
                      final v = (_start - d.offsetFromOrigin.dy / 8)
                          .clamp(-12.0, 12.0)
                          .roundToDouble();
                      if (v != widget.value) widget.onChanged(v);
                    }
                  : null
              ..onLongPressEnd = (_) => setState(() => _held = false),
          ),
          DoubleTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
            () => DoubleTapGestureRecognizer(),
            (r) => r..onDoubleTap = widget.enabled ? () => _set(0) : null,
          ),
        },
        child: Opacity(
          opacity: widget.enabled ? 1 : 0.45,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(txt,
                style: TextStyle(
                    fontSize: AppType.caption,
                    fontWeight: FontWeight.w700,
                    color: v == 0 ? context.palette.textDim : context.palette.amber)),
            const SizedBox(height: 4),
            AnimatedScale(
              scale: _held ? 1.1 : 1,
              duration: const Duration(milliseconds: 120),
              child: CustomPaint(
                size: const Size(52, 52),
                painter: _KnobPainter(v, context.palette.amber, context.palette.red),
              ),
            ),
            const SizedBox(height: 4),
            Text(widget.label,
                style: TextStyle(fontSize: AppType.micro, color: context.palette.textDim)),
          ]),
        ),
      ),
    );
  }
}

class _KnobPainter extends CustomPainter {
  final double v;
  final Color brass, glow;
  const _KnobPainter(this.v, this.brass, this.glow);

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    // Escala: puntos de −12 a +12 (270°).
    const start = 0.75 * math.pi, sweep = 1.5 * math.pi;
    final tick = Paint()..color = brass.withValues(alpha: 0.5);
    for (var k = 0; k <= 12; k++) {
      final a = start + sweep * k / 12;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r - 1.5), 1.3, tick);
    }
    // Cuerpo negro con aro dorado.
    canvas.drawCircle(c, r - 6, Paint()..color = const Color(0xFF0E0C0A));
    canvas.drawCircle(
        c,
        r - 6,
        Paint()
          ..color = brass
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    // Puntero «cabeza de pollo».
    final a = start + sweep * ((v + 12) / 24);
    final dir = Offset(math.cos(a), math.sin(a));
    final tip = c + dir * (r - 9);
    final back = c - dir * (r * 0.25);
    final side = Offset(-dir.dy, dir.dx) * 4;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(back.dx + side.dx, back.dy + side.dy)
      ..lineTo(back.dx - side.dx, back.dy - side.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFEADBB4));
    canvas.drawCircle(tip, 2.2, Paint()..color = v == 0 ? brass : glow);
  }

  @override
  bool shouldRepaint(covariant _KnobPainter old) =>
      old.v != v || old.brass != brass || old.glow != glow;
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.gains, this.color);
  final List<double> gains;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / gains.length;
    final pts = <Offset>[
      for (var i = 0; i < gains.length; i++)
        Offset(w * i + w / 2, size.height / 2 - gains[i] / 12 * (size.height / 2)),
    ];
    final mid = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), mid);
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final p0 = pts[i - 1];
      final p1 = pts[i];
      final cx = (p0.dx + p1.dx) / 2;
      path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }
    final fill = Path.from(path)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) => true;
}
