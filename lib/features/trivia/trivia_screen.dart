import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../theme/app_theme.dart';
import '../../widgets/card_share.dart';
import 'trivia_viewmodel.dart';
import '../../widgets/state_views.dart';

/// «Trivia del riff»: suenan 15 segundos y adivinas la canción.
class TriviaScreen extends ConsumerStatefulWidget {
  const TriviaScreen({super.key});

  @override
  ConsumerState<TriviaScreen> createState() => _TriviaScreenState();
}

class _TriviaScreenState extends ConsumerState<TriviaScreen> {
  // El fragmento de 15 s suena aparte: no toca la cola ni el reproductor.
  final AudioPlayer _p = AudioPlayer();
  late final TriviaRepository _repo = ref.read(triviaRepositoryProvider);
  late final bool _wasPlaying;
  Timer? _cut;

  TriviaViewModel get _vm => ref.read(triviaViewModelProvider.notifier);
  TriviaState get _s => ref.read(triviaViewModelProvider);

  @override
  void initState() {
    super.initState();
    _wasPlaying = _repo.pauseMain();
    _start(daily: true);
  }

  @override
  void dispose() {
    _cut?.cancel();
    _p.dispose();
    if (_wasPlaying) _repo.resumeMain();
    super.dispose();
  }

  Future<void> _start({required bool daily}) async {
    await _vm.start(daily: daily);
    if (mounted && _s.rounds.isNotEmpty) unawaited(_play());
  }

  Future<void> _play() async {
    _cut?.cancel();
    final r = _s.round;
    if (r == null) return;
    try {
      await _p.setUrl(r.preview);
      await _p.seek(const Duration(seconds: 5));
      unawaited(_p.play());
      _cut = Timer(const Duration(seconds: 15), () => _p.pause());
    } catch (e) {
      _repo.warn(e);
    }
  }

  Future<void> _pick(int k) async {
    final r = _s.round;
    if (r == null || _s.picked != null) return;
    final view = View.of(context);
    final ok = await _vm.pick(k);
    unawaited(SemanticsService.sendAnnouncement(
        view, ok ? 'Correcto' : 'No. Era ${r.options[r.answer]}', TextDirection.ltr));
  }

  void _next() {
    _vm.next();
    if (_s.finished) {
      _p.pause();
    } else {
      _play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(triviaViewModelProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Trivia del riff')),
      body: s.loading
          ? const SkeletonList()
          : s.rounds.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                      'Necesito saber qué bandas te gustan: elige tus bandas en Ajustes › Mis bandas o escucha un poco de música.',
                      style: TextStyle(color: context.palette.textDim)),
                )
              : s.finished
                  ? _end(s)
                  : _question(s),
    );
  }

  Widget _question(TriviaState s) {
    final r = s.round!;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(s.header,
          style: TextStyle(color: context.palette.amber, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      const SizedBox(height: 6),
      Text('¿Qué canción de ${r.artist} es?',
          style: const TextStyle(fontSize: AppType.title, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
            onPressed: _play,
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Escuchar otra vez')),
      ),
      const SizedBox(height: 8),
      for (var k = 0; k < r.options.length; k++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _option(s, r, k),
        ),
      if (s.picked != null) ...[
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                _p.pause();
                _vm.queueNext();
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Quedó de siguiente en tu cola.')));
              },
              icon: const Icon(Icons.queue_music_rounded),
              label: const Text('A la cola'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
                onPressed: _next,
                child: Text(s.last ? 'Ver resultado' : 'Siguiente')),
          ),
        ]),
      ],
    ]);
  }

  Widget _option(TriviaState s, TriviaRound r, int k) {
    final shown = s.picked != null;
    final right = k == r.answer;
    final color = !shown
        ? context.palette.surface
        : right
            ? Colors.green.withValues(alpha: 0.35)
            : k == s.picked
                ? Colors.red.withValues(alpha: 0.35)
                : context.palette.surface;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: shown ? null : () => _pick(k),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(children: [
            Expanded(
                child: Text(r.options[k],
                    style: const TextStyle(fontSize: AppType.bodyLg, fontWeight: FontWeight.w600))),
            if (shown && right) const Icon(Icons.check_circle_rounded, semanticLabel: 'Correcta'),
            if (shown && !right && k == s.picked)
              const Icon(Icons.cancel_rounded, semanticLabel: 'Tu respuesta'),
          ]),
        ),
      ),
    );
  }

  Widget _end(TriviaState s) {
    final streak = s.streak;
    final total = s.rounds.length;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('${s.score} de $total',
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900)),
      Text(s.verdict, style: TextStyle(color: context.palette.textDim, fontSize: AppType.bodyLg)),
      const SizedBox(height: 16),
      if (s.playedToday)
        Text('Racha: $streak ${streak == 1 ? 'día' : 'días'} · Mejor: ${s.best}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () {
          final d = DateTime.now();
          final g = s.grid;
          showCardShare(context,
              kicker: s.daily ? 'RIFF DEL DÍA · ${d.day}/${d.month}' : 'TRIVIA DEL RIFF',
              title: '${s.score} de $total  $g',
              lines: [
                // Sin decir las respuestas (para no dañarle el reto a nadie).
                if (s.playedToday) 'Racha: $streak días',
                s.daily ? 'Mismo reto para todos hoy' : 'Práctica con tus artistas',
              ],
              text: s.daily
                  ? 'Riff del día ${d.day}/${d.month} en RockPlay IA: $g ${s.score}/$total. ¿Me ganas?'
                  : 'Saqué ${s.score} de $total en la Trivia del riff de RockPlay IA.');
        },
        icon: const Icon(Icons.ios_share_rounded),
        label: const Text('Compartir resultado'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => _start(daily: false),
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Otra ronda de práctica'),
      ),
      const SizedBox(height: 8),
      Text('El Riff del día es igual para todos y cambia cada día; la práctica usa tus artistas y no cuenta para la racha.',
          style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
    ]);
  }
}
