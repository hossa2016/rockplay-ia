import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/amp_tuner.dart';
import '../services/mix_service.dart';
import '../theme/app_theme.dart';

/// «Afinador de distorsión»: cuatro perillas de amplificador para mover el
/// algoritmo. Se giran arrastrando hacia arriba o abajo (o con TalkBack:
/// deslizar arriba/abajo sube y baja de a 10 %).
class AmpTunerScreen extends StatefulWidget {
  const AmpTunerScreen({super.key});

  @override
  State<AmpTunerScreen> createState() => _AmpTunerScreenState();
}

class _AmpTunerScreenState extends State<AmpTunerScreen> {
  AmpTuner? _t;

  @override
  void initState() {
    super.initState();
    AmpTuner.load().then((t) {
      if (mounted) setState(() => _t = t);
    });
  }

  Future<void> _set(AmpTuner t) async {
    setState(() => _t = t);
    await t.save();
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(title: const Text('Afinador de distorsión')),
      body: t == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Usar las perillas en Tu mix',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      'Apagado, Tu mix se arma como siempre con lo que escuchas.',
                      style: TextStyle(color: context.palette.textDim)),
                  value: t.enabled,
                  onChanged: (v) => _set(t.copyWith(enabled: v)),
                ),
                const SizedBox(height: 16),
                Opacity(
                  opacity: t.enabled ? 1 : 0.45,
                  child: IgnorePointer(
                    ignoring: !t.enabled,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1714),
                        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
                        border: Border.all(color: const Color(0xFF3A332B), width: 2),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        runSpacing: 20,
                        children: [
                          _Knob(
                              label: 'GANANCIA',
                              low: 'Suave',
                              high: 'Pesado',
                              value: t.gain,
                              onChanged: (v) => _set(t.copyWith(gain: v))),
                          _Knob(
                              label: 'ÉPOCA',
                              low: 'Clásicos',
                              high: 'Actual',
                              value: t.era,
                              onChanged: (v) => _set(t.copyWith(era: v))),
                          _Knob(
                              label: 'DESCUBRIR',
                              low: 'Lo de siempre',
                              high: 'Nuevo',
                              value: t.discovery,
                              onChanged: (v) => _set(t.copyWith(discovery: v))),
                          _Knob(
                              label: 'IDIOMA',
                              low: 'Inglés',
                              high: 'Español',
                              value: t.language,
                              onChanged: (v) => _set(t.copyWith(language: v))),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (t.enabled)
                  Text(
                    'Ahora suena más a: ${t.nearestGenres(MixService.genre).map((g) => g.title).join(', ')}.',
                    style: TextStyle(color: context.palette.textDim, height: 1.4),
                  ),
              ],
            ),
    );
  }
}

class _Knob extends StatelessWidget {
  final String label, low, high;
  final double value;
  final ValueChanged<double> onChanged;
  const _Knob(
      {required this.label,
      required this.low,
      required this.high,
      required this.value,
      required this.onChanged});

  void _nudge(double d) {
    HapticFeedback.selectionClick();
    onChanged((value + d).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final pct = (value * 100).round();
    return Semantics(
      slider: true,
      label: '$label, de $low a $high',
      value: '$pct %',
      increasedValue: '${math.min(100, pct + 10)} %',
      decreasedValue: '${math.max(0, pct - 10)} %',
      onIncrease: () => _nudge(0.1),
      onDecrease: () => _nudge(-0.1),
      child: ExcludeSemantics(
        child: SizedBox(
          width: 140,
          child: Column(children: [
            Text(label,
                style: const TextStyle(
                    color: Color(0xFFE8DCC8),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    fontSize: 12)),
            const SizedBox(height: 8),
            GestureDetector(
              onVerticalDragUpdate: (d) =>
                  onChanged((value - d.delta.dy / 180).clamp(0.0, 1.0)),
              onDoubleTap: () => onChanged(0.5),
              child: SizedBox(
                width: 96,
                height: 96,
                child: CustomPaint(painter: _KnobPainter(value)),
              ),
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(low,
                  style: const TextStyle(color: Color(0xFFB8AC98), fontSize: 11)),
              Text(high,
                  style: const TextStyle(color: Color(0xFFB8AC98), fontSize: 11)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Perilla de amplificador: 270° de giro, marcas alrededor y un punto.
class _KnobPainter extends CustomPainter {
  final double v;
  _KnobPainter(this.v);

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    const start = math.pi * 0.75, sweep = math.pi * 1.5;
    final ticks = Paint()
      ..color = const Color(0xFF8A7F6E)
      ..strokeWidth = 2;
    for (var i = 0; i <= 10; i++) {
      final a = start + sweep * i / 10;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * (r - 2),
          c + Offset(math.cos(a), math.sin(a)) * (r - 9), ticks);
    }
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - 4),
        start,
        sweep * v,
        false,
        Paint()
          ..color = const Color(0xFFFFB02E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    canvas.drawCircle(
        c,
        r - 14,
        Paint()
          ..shader = const RadialGradient(
                  colors: [Color(0xFF4A423A), Color(0xFF15120F)],
                  center: Alignment(-0.3, -0.4))
              .createShader(Rect.fromCircle(center: c, radius: r - 14)));
    final a = start + sweep * v;
    canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r - 24), 4,
        Paint()..color = const Color(0xFFF5EBDC));
  }

  @override
  bool shouldRepaint(_KnobPainter o) => o.v != v;
}
