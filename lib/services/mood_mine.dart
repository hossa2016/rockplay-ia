import 'dart:async';
import 'dart:convert';

import '../models/song.dart';
import 'app_log.dart';
import 'data_saver.dart';
import 'deezer_service.dart';
import 'download_service.dart';
import 'library_service.dart';
import 'prefs.dart';

/// «Ánimos con tu música»: antes de pedir a la IA, busca en lo tuyo
/// (favoritas, historial, tus MP3 y descargas) canciones con el ritmo del
/// ánimo. El ritmo (BPM) se aprende de Deezer una vez por canción, solo con
/// Wi-Fi, y queda guardado en el teléfono.
class MoodMine {
  MoodMine._();

  static const String _key = 'mood_bpm_v1';

  /// Rango de BPM de cada botón de ánimo (null si no es un ánimo).
  static (int, int)? range(String mood) => switch (mood) {
        'Melancólico' => (0, 99),
        'Para concentrarme' => (0, 104),
        'De carretera' => (90, 140),
        'Con energía' || 'Para entrenar' => (118, 220),
        'Para bailar' => (100, 135),
        _ => null,
      };

  static bool fits(String mood, int bpm) {
    final r = range(mood);
    return r != null && bpm > 0 && bpm >= r.$1 && bpm <= r.$2;
  }

  static Map<String, int>? _cache;
  static bool _learning = false;

  static Future<Map<String, int>> _load() async {
    if (_cache != null) return _cache!;
    try {
      final raw = (await Prefs.get()).getString(_key);
      _cache = raw == null
          ? <String, int>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map)
              .map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (e) {
      AppLog.w('mood_mine', e);
      _cache = <String, int>{};
    }
    return _cache!;
  }

  static Future<void> _save() async {
    try {
      await (await Prefs.get()).setString(_key, jsonEncode(_cache ?? {}));
    } catch (e) {
      AppLog.w('mood_mine', e);
    }
  }

  /// Tus canciones, sin repetir: primero favoritas, luego historial, MP3 y
  /// descargas.
  static Future<List<Song>> _yours() async {
    final out = <Song>[];
    final seen = <String>{};
    void add(Iterable<Song> l) {
      for (final s in l) {
        if (s.title.isEmpty || s.artist.isEmpty) continue;
        if (seen.add(s.matchKey)) out.add(s);
      }
    }

    try {
      add(await LibraryService.instance.favorites());
      add(await LibraryService.instance.history());
      final dl = DownloadService.instance;
      await dl.load();
      add(dl.itemsOf(mp3: true).map((o) => o.song));
      add(dl.itemsOf(mp3: false).map((o) => o.song));
    } catch (e) {
      AppLog.w('mood_mine', e);
    }
    return out;
  }

  /// Elige entre [candidates] las que tienen un BPM conocido del ánimo.
  static List<Song> choose(
      String mood, List<Song> candidates, Map<String, int> bpm, int max) {
    final l = [
      for (final s in candidates)
        if (fits(mood, bpm[s.matchKey] ?? 0)) s
    ]..shuffle();
    return l.take(max).toList();
  }

  /// Hasta [max] canciones tuyas con el ritmo de [mood] (vacío si aún no se
  /// conoce el ritmo de ninguna). Aprovecha para aprender el ritmo de otras
  /// en segundo plano si hay Wi-Fi.
  static Future<List<Song>> pick(String mood, {required int max}) async {
    if (range(mood) == null || max <= 0) return const [];
    final yours = await _yours();
    final bpm = await _load();
    unawaited(_learn(yours));
    return choose(mood, yours, bpm, max);
  }

  /// Aprende el BPM de hasta 40 canciones que aún no lo tienen (solo Wi-Fi).
  static Future<void> _learn(List<Song> songs) async {
    if (_learning) return;
    _learning = true;
    try {
      if (!await DataSaver.instance.onWifi()) return;
      final bpm = await _load();
      final dz = DeezerService();
      var n = 0;
      for (final s in songs) {
        if (n >= 40) break;
        if (bpm.containsKey(s.matchKey)) continue;
        n++;
        final b = (await dz.bpm(s.artist, s.title)).round();
        // 0 también se guarda: Deezer no lo sabe y no se vuelve a preguntar.
        bpm[s.matchKey] = b;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (n > 0) await _save();
    } catch (e) {
      AppLog.w('mood_mine', e);
    } finally {
      _learning = false;
    }
  }
}
