import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import 'amp_viewmodel.dart';
import '../../theme/swatch.dart';

/// «Afinador de distorsión»: cuatro perillas de amplificador para mover el
/// algoritmo. Se giran arrastrando hacia arriba o abajo (o con TalkBack:
/// deslizar arriba/abajo sube y baja de a 10 %).
class AmpTunerScreen extends ConsumerWidget {
  const AmpTunerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(ampViewModelProvider);
    final vm = ref.read(ampViewModelProvider.notifier);
    final like = vm.soundsLike;
    Future<void> set(AmpTuner n) => vm.set(n);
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
                  onChanged: (v) => set(t.copyWith(enabled: v)),
                ),
                const SizedBox(height: 16),
                Opacity(
                  opacity: t.enabled ? 1 : 0.45,
                  child: IgnorePointer(
                    ignoring: !t.enabled,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
                      decoration: BoxDecoration(
                        color: Swatch.ampPanel,
                        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
                        border: Border.all(color: Swatch.ampPanelEdge, width: 2),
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
                              onChanged: (v) => set(t.copyWith(gain: v))),
                          _Knob(
                              label: 'ÉPOCA',
                              low: 'Clásicos',
                              high: 'Actual',
                              value: t.era,
                              onChanged: (v) => set(t.copyWith(era: v))),
                          _Knob(
                              label: 'DESCUBRIR',
                              low: 'Lo de siempre',
                              high: 'Nuevo',
                              value: t.discovery,
                              onChanged: (v) => set(t.copyWith(discovery: v))),
                          _Knob(
                              label: 'IDIOMA',
                              low: 'Inglés',
                              high: 'Español',
                              value: t.language,
                              onChanged: (v) => set(t.copyWith(language: v))),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (like.isNotEmpty)
                  Text(
                    like,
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
                    color: Swatch.ampLabel,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    fontSize: AppType.caption)),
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
                  style: const TextStyle(color: Swatch.ampLabelDim, fontSize: AppType.micro)),
              Text(high,
                  style: const TextStyle(color: Swatch.ampLabelDim, fontSize: AppType.micro)),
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
      ..color = Swatch.ampTick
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
          ..color = Swatch.rockAmber
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    canvas.drawCircle(
        c,
        r - 14,
        Paint()
          ..shader = const RadialGradient(
                  colors: [Swatch.ampKnobLight, Swatch.ampBg],
                  center: Alignment(-0.3, -0.4))
              .createShader(Rect.fromCircle(center: c, radius: r - 14)));
    final a = start + sweep * v;
    canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r - 24), 4,
        Paint()..color = Swatch.ampKnobDot);
  }

  @override
  bool shouldRepaint(_KnobPainter o) => o.v != v;
}
