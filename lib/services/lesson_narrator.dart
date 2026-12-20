import 'dart:async';

import '../models/song.dart';
import 'dj_voice.dart';
import 'playback_ui.dart';
import 'rock_history.dart';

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

  /// Paso de la lección que corresponde a lo que suena: artista Y título
  /// (antes solo artista: si una banda salía dos veces, decía el dato de la
  /// otra canción). -1 si no es de la lección.
  static int match(List<LessonStep> steps, String artist, String title) {
    String n(String x) => x
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '')
        .replaceAll(RegExp(r'[^a-z0-9áéíóúñü]'), '');
    final a = n(artist), t = n(title);
    for (var i = 0; i < steps.length; i++) {
      final sa = n(steps[i].artist), st = n(steps[i].title);
      final sameArtist = a.contains(sa) || sa.contains(a);
      final sameTitle = t.contains(st) || st.contains(t);
      if (sameArtist && sameTitle) return i;
    }
    return -1;
  }

  static void _onSong() {
    final l = _lesson;
    final Song? s = PlaybackUi.instance.song.value;
    if (l == null || s == null) return;
    final i = match(_steps, s.artist, s.title);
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
