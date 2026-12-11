import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:just_audio/just_audio.dart';

import '../services/playback_service.dart';
import '../services/riff_trivia.dart';
import '../theme/app_theme.dart';
import '../widgets/card_share.dart';
import '../services/playback_ui.dart';
import '../services/app_log.dart';

/// «Trivia del riff»: suenan 15 segundos y adivinas la canción.
class TriviaScreen extends StatefulWidget {
  const TriviaScreen({super.key});

  @override
  State<TriviaScreen> createState() => _TriviaScreenState();
}

class _TriviaScreenState extends State<TriviaScreen> {
  final AudioPlayer _p = AudioPlayer();
  List<TriviaRound> _rounds = const [];
  bool _loading = true;
  bool _daily = true;
  bool _playedToday = false;
  int _i = 0, _score = 0;
  int? _picked;
  final List<bool> _hits = [];
  Map<String, dynamic> _stats = {};
  bool _wasPlaying = false;
  Timer? _cut;

  @override
  void initState() {
    super.initState();
    _wasPlaying = PlaybackUi.instance.playing.value;
    if (_wasPlaying) PlaybackService.instance.pause();
    _start(daily: true);
  }

  @override
  void dispose() {
    _cut?.cancel();
    _p.dispose();
    if (_wasPlaying) PlaybackService.instance.play();
    super.dispose();
  }

  Future<void> _start({required bool daily}) async {
    setState(() {
      _loading = true;
      _daily = daily;
      _i = 0;
      _score = 0;
      _picked = null;
      _hits.clear();
    });
    _stats = await RiffTrivia.stats();
    _playedToday = _stats['day'] == RiffTrivia.today();
    // Si ya jugó el reto de hoy, se pasa a práctica libre.
    if (daily && _playedToday) _daily = false;
    final r = await RiffTrivia.build(daily: _daily);
    if (!mounted) return;
    setState(() {
      _rounds = r;
      _loading = false;
    });
    if (r.isNotEmpty) unawaited(_play());
  }

  Future<void> _play() async {
    _cut?.cancel();
    try {
      await _p.setUrl(_rounds[_i].preview);
      await _p.seek(const Duration(seconds: 5));
      unawaited(_p.play());
      _cut = Timer(const Duration(seconds: 15), () => _p.pause());
    } catch (e) { AppLog.w('trivia_screen', e); }
  }

  Future<void> _pick(int k) async {
    if (_picked != null) return;
    final ok = k == _rounds[_i].answer;
    setState(() {
      _picked = k;
      _hits.add(ok);
      if (ok) _score++;
    });
    unawaited(SemanticsService.sendAnnouncement(
        View.of(context),
        ok ? 'Correcto' : 'No. Era ${_rounds[_i].options[_rounds[_i].answer]}',
        TextDirection.ltr));
    if (_i == _rounds.length - 1 && _daily) {
      _stats = await RiffTrivia.saveDaily(_score);
      _playedToday = true;
      if (mounted) setState(() {});
    }
  }

  void _next() {
    if (_i < _rounds.length - 1) {
      setState(() {
        _i++;
        _picked = null;
      });
      _play();
    } else {
      setState(() => _i = _rounds.length); // fin
      _p.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trivia del riff')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rounds.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                      'Necesito saber qué bandas te gustan: elige tus bandas en Ajustes › Mis bandas o escucha un poco de música.',
                      style: TextStyle(color: context.palette.textDim)),
                )
              : _i >= _rounds.length
                  ? _end()
                  : _question(),
    );
  }

  Widget _question() {
    final r = _rounds[_i];
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(_daily ? 'RIFF DEL DÍA · ${_i + 1} de ${_rounds.length}' : 'PRÁCTICA · ${_i + 1} de ${_rounds.length}',
          style: TextStyle(color: context.palette.amber, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      const SizedBox(height: 6),
      Text('¿Qué canción de ${r.artist} es?',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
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
          child: _option(r, k),
        ),
      if (_picked != null) ...[
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                _p.pause();
                PlaybackService.instance.queuePlayNext(RiffTrivia.songOf(r));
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
                child: Text(_i < _rounds.length - 1 ? 'Siguiente' : 'Ver resultado')),
          ),
        ]),
      ],
    ]);
  }

  Widget _option(TriviaRound r, int k) {
    final shown = _picked != null;
    final right = k == r.answer;
    final color = !shown
        ? context.palette.surface
        : right
            ? Colors.green.withValues(alpha: 0.35)
            : k == _picked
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
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
            if (shown && right) const Icon(Icons.check_circle_rounded, semanticLabel: 'Correcta'),
            if (shown && !right && k == _picked)
              const Icon(Icons.cancel_rounded, semanticLabel: 'Tu respuesta'),
          ]),
        ),
      ),
    );
  }

  Widget _end() {
    final streak = _stats['streak'] ?? 0;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('$_score de ${_rounds.length}',
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900)),
      Text(
          _score == _rounds.length
              ? '¡Oído absoluto de rockero!'
              : _score >= 3
                  ? 'Bien ahí: conoces tus discos.'
                  : 'Toca escuchar más esos discos.',
          style: TextStyle(color: context.palette.textDim, fontSize: 16)),
      const SizedBox(height: 16),
      if (_playedToday)
        Text('Racha: $streak ${streak == 1 ? 'día' : 'días'} · Mejor: ${_stats['best'] ?? 0}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () {
          final d = DateTime.now();
          final g = RiffTrivia.grid(_hits);
          showCardShare(context,
              kicker: _daily ? 'RIFF DEL DÍA · ${d.day}/${d.month}' : 'TRIVIA DEL RIFF',
              title: '$_score de ${_rounds.length}  $g',
              lines: [
                // Sin decir las respuestas (para no dañarle el reto a nadie).
                if (_playedToday) 'Racha: $streak días',
                _daily ? 'Mismo reto para todos hoy' : 'Práctica con tus artistas',
              ],
              text: _daily
                  ? 'Riff del día ${d.day}/${d.month} en RockPlay IA: $g $_score/${_rounds.length}. ¿Me ganas?'
                  : 'Saqué $_score de ${_rounds.length} en la Trivia del riff de RockPlay IA.');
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
