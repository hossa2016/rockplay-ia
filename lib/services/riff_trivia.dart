import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../models/song.dart';
import 'data_saver.dart';
import 'mix_service.dart';
import 'music_mode.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Una ronda: suena un pedazo (vista previa de Deezer) y hay que
/// adivinar la canción entre 4 del mismo artista.
class TriviaRound {
  final String artist;
  final String preview;
  final List<String> options;
  final int answer;
  const TriviaRound(this.artist, this.preview, this.options, this.answer);
}

/// «Trivia del riff»: reto diario de 5 rondas con tus artistas.
class RiffTrivia {
  RiffTrivia._();

  static String today() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  /// Artistas del «Riff del día»: lista curada, igual para todos, así los
  /// amigos pueden comparar su resultado.
  static Future<List<String>> _dailyArtists() async {
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/trivia/riff_del_dia.json')) as Map;
      final l = j[MusicModeService.general ? 'general' : 'rock'] as List;
      return [for (final a in l) '$a'];
    } catch (err) {
      AppLog.w('riff_trivia', err);
      return const [];
    }
  }

  static Future<List<TriviaRound>> build({bool daily = true}) async {
    var artists = daily ? await _dailyArtists() : await MixService.personalArtists();
    if (!daily && artists.length < 5) {
      artists = {...artists, ...await MixService.seedArtists()}.toList();
    }
    if (artists.isEmpty) return const [];
    // El reto del día es el mismo todo el día (misma semilla).
    // Semilla numérica estable (String.hashCode no es igual en todas las
    // versiones): AAAAMMDD.
    final d = DateTime.now();
    final rnd = daily ? Random(d.year * 10000 + d.month * 100 + d.day) : Random();
    final pool = List<String>.of(artists)..shuffle(rnd);
    final out = <TriviaRound>[];
    for (final a in pool) {
      if (out.length >= 5) break;
      final r = await _round(a, rnd);
      if (r != null) out.add(r);
    }
    return out;
  }

  static Future<TriviaRound?> _round(String artist, Random rnd) async {
    try {
      final uri = Uri.parse('https://api.deezer.com/search')
          .replace(queryParameters: {'q': 'artist:"$artist"', 'limit': '25'});
      // Las vistas previas vencen: caché corta.
      final j = await DataSaver.instance
          .getJson(uri.toString(), ttl: const Duration(minutes: 20));
      final data = (j is Map ? j['data'] as List? : null) ?? const [];
      final tracks = <(String, String)>[];
      final seen = <String>{};
      for (final t in data) {
        if (t is! Map) continue;
        final art = '${(t['artist'] as Map?)?['name'] ?? ''}';
        if (art.toLowerCase() != artist.toLowerCase()) continue;
        final title = '${t['title_short'] ?? t['title'] ?? ''}'.trim();
        final p = '${t['preview'] ?? ''}';
        if (title.isEmpty || p.isEmpty) continue;
        if (!seen.add(_norm(title))) continue;
        tracks.add((title, p));
      }
      if (tracks.length < 4) return null;
      // Mismo orden de partida para todos antes de barajar con la semilla.
      tracks.sort((a, b) => a.$1.compareTo(b.$1));
      tracks.shuffle(rnd);
      final pick = tracks.take(4).toList();
      final ans = rnd.nextInt(4);
      return TriviaRound(artist, pick[ans].$2, [for (final t in pick) t.$1], ans);
    } catch (err) {
      AppLog.w('riff_trivia', err);
      return null;
    }
  }

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\(.*?\)|\[.*?\]|- .*remaster.*'), '')
      .replaceAll(RegExp(r'[^a-z0-9áéíóúñü ]'), '')
      .trim();

  // ---------------------------------------------------------------- marcador

  static const String _key = 'riff_trivia_v1';

  static Future<Map<String, dynamic>> stats() async {
    final sp = await Prefs.get();
    try {
      return Map<String, dynamic>.from(jsonDecode(sp.getString(_key) ?? '{}') as Map);
    } catch (err) {
      AppLog.w('riff_trivia', err);
      return {};
    }
  }

  /// Guarda el resultado del reto diario. Racha: días seguidos jugando.
  static Future<Map<String, dynamic>> saveDaily(int score) async {
    final s = await stats();
    final t = today();
    if (s['day'] == t) return s; // ya jugó hoy
    final y = DateTime.now().subtract(const Duration(days: 1));
    final yk = '${y.year}-${y.month}-${y.day}';
    s['streak'] = s['day'] == yk ? ((s['streak'] as int? ?? 0) + 1) : 1;
    s['day'] = t;
    s['score'] = score;
    s['best'] = max(score, s['best'] as int? ?? 0);
    s['total'] = (s['total'] as int? ?? 0) + score;
    final sp = await Prefs.get();
    await sp.setString(_key, jsonEncode(s));
    return s;
  }

  /// Cuadrícula para compartir: 🟩 acierto, 🟥 fallo.
  static String grid(List<bool> hits) =>
      hits.map((h) => h ? '🟩' : '🟥').join();

  /// Canción para escuchar completa después de la ronda.
  static Song songOf(TriviaRound r) {
    final t = r.options[r.answer];
    return Song(title: t, artist: r.artist, query: '${r.artist} $t');
  }
}
