import 'dart:async';

import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/dj_voice.dart';
import '../services/playback_service.dart';
import '../services/rock_history.dart';
import '../theme/app_theme.dart';
import '../widgets/playback_ui.dart';
import '../widgets/player_route.dart';

/// Lecciones de historia: rutas escuchables con un dato narrado por el
/// locutor antes de cada canción, y el progreso guardado.
class LessonsScreen extends StatelessWidget {
  const LessonsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lecciones de historia')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Escucha la historia: cada canción llega con un dato contado por el locutor.',
              style: TextStyle(color: AppColors.textDim, height: 1.4)),
          const SizedBox(height: 12),
          for (final l in RockHistory.lessons)
            FutureBuilder<int>(
              future: RockHistory.progress(l),
              builder: (context, snap) {
                final done = snap.data ?? 0;
                return Card(
                  child: ListTile(
                    leading: Icon(Icons.school_rounded, color: AppColors.amber),
                    title: Text(l.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${done == 0 ? 'Sin empezar' : 'Vas en la canción $done'}'
                        '${l.curated ? ' · curada a mano' : ''}',
                        style: TextStyle(color: AppColors.textDim)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => LessonScreen(lesson: l))),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class LessonScreen extends StatefulWidget {
  final Lesson lesson;
  const LessonScreen({super.key, required this.lesson});

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  List<LessonStep>? _steps;
  int _done = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await RockHistory.steps(widget.lesson);
    final d = await RockHistory.progress(widget.lesson);
    if (mounted) {
      setState(() {
        _steps = s;
        _done = d;
      });
    }
  }

  Future<void> _play(int from) async {
    final s = _steps;
    if (s == null || s.isEmpty) return;
    LessonNarrator.start(widget.lesson, s);
    nowSource.value = 'Lección · ${widget.lesson.title}';
    await PlaybackService.instance.playQueue([for (final x in s) x.song], from);
  }

  @override
  Widget build(BuildContext context) {
    final s = _steps;
    return Scaffold(
      appBar: AppBar(title: Text(widget.lesson.title)),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : s.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('No pude armar la lección ahora (hace falta la IA).',
                        style: TextStyle(color: AppColors.textDim)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                          onPressed: () => _play(0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Empezar'),
                        ),
                      ),
                      if (_done > 0 && _done < s.length) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                            onPressed: () => _play(_done),
                            child: Text('Seguir (${_done + 1})'),
                          ),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 12),
                    for (var i = 0; i < s.length; i++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor:
                              i < _done ? AppColors.amber : AppColors.surfaceHigh,
                          child: Text('${i + 1}',
                              style: TextStyle(
                                  color: i < _done ? Colors.black : AppColors.text)),
                        ),
                        title: Text('${s[i].artist} – ${s[i].title}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(s[i].fact,
                            style: TextStyle(color: AppColors.textDim, height: 1.35)),
                        onTap: () => _play(i),
                      ),
                    Text(
                        widget.lesson.curated
                            ? 'Ruta curada a mano.'
                            : 'Generada por IA. Cada canción se verificó en Deezer; los datos no los revisó una persona.',
                        style: TextStyle(
                            color: AppColors.textFaint, fontSize: AppType.caption)),
                    if (!widget.lesson.curated)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () async {
                            await RockHistory.forgetLesson(widget.lesson);
                            setState(() => _steps = null);
                            _load();
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Regenerar'),
                        ),
                      ),
                  ],
                ),
    );
  }
}

/// Mientras suena una lección, el locutor dice el dato de cada canción y se
/// guarda el progreso. Se apaga solo si suena otra cosa.
class LessonNarrator {
  LessonNarrator._();
  static Lesson? _lesson;
  static List<LessonStep> _steps = const [];
  static bool _hooked = false;
  static String _last = '';

  static void start(Lesson l, List<LessonStep> steps) {
    _lesson = l;
    _steps = steps;
    _last = '';
    if (!_hooked) {
      _hooked = true;
      PlaybackUi.instance.song.addListener(_onSong);
    }
  }

  static void _onSong() {
    final l = _lesson;
    final Song? s = PlaybackUi.instance.song.value;
    if (l == null || s == null) return;
    final i = _steps.indexWhere((x) =>
        s.artist.toLowerCase().contains(x.artist.toLowerCase()) ||
        x.artist.toLowerCase().contains(s.artist.toLowerCase()));
    if (i < 0) {
      // Sonó algo fuera de la lección: se apaga.
      _lesson = null;
      return;
    }
    final key = '$i';
    if (key == _last) return;
    _last = key;
    unawaited(RockHistory.setProgress(l, i + 1));
    final fact = _steps[i].fact;
    if (fact.isNotEmpty) unawaited(DjVoice.instance.say(fact));
  }
}
