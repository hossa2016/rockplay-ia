import 'dart:convert';
import 'dart:math';

import '../models/song.dart';
import 'app_log.dart';
import 'block_service.dart';
import 'stats_service.dart';

/// El gusto de un amigo, tal como llega en su código «rpt1.…».
class FriendTaste {
  final String name;
  /// Artista → cuántas veces lo escuchó (sus 30 más oídos).
  final Map<String, int> artists;
  /// Sus canciones más escuchadas (hasta 25).
  final List<Song> songs;
  const FriendTaste(this.name, this.artists, this.songs);
}

/// Resultado de mezclar tu gusto con el de un amigo.
class Blend {
  final int affinity; // 0–100
  final List<String> shared; // artistas en común, de más a menos
  final List<Song> mix;
  const Blend(this.affinity, this.shared, this.mix);
}

/// «Mezcla con un amigo»: cada uno comparte un código con sus artistas y
/// canciones más escuchadas de los últimos 90 días (nada más: ni historial
/// completo ni horas). Al abrir el del otro sale el % de afinidad, los
/// artistas en común y una lista con lo de los dos.
class TasteBlend {
  TasteBlend._();

  static const String prefix = 'rpt1.';
  static const int maxLen = 12000;

  static String pack(String name, Map<String, int> artists, List<Song> songs) {
    final j = jsonEncode({
      'n': name.trim().isEmpty ? 'Un amigo' : name.trim(),
      'a': [for (final e in artists.entries.take(30)) [e.key, e.value]],
      's': [
        for (final s in songs.take(25)) [s.artist, s.title, s.videoId],
      ],
    });
    return prefix + base64Url.encode(utf8.encode(j)).replaceAll('=', '');
  }

  static String? find(String text) =>
      RegExp(r'rpt1\.[A-Za-z0-9_-]+').firstMatch(text)?.group(0);

  static String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;

  static FriendTaste? unpack(String code) {
    try {
      var b = code.trim();
      if (!b.startsWith(prefix) || b.length > maxLen) return null;
      b = b.substring(prefix.length);
      while (b.length % 4 != 0) {
        b += '=';
      }
      final j = jsonDecode(utf8.decode(base64Url.decode(b)));
      if (j is! Map) return null;
      final artists = <String, int>{};
      for (final e in (j['a'] as List? ?? const [])) {
        if (e is! List || e.length < 2) continue;
        final a = _cut('${e[0]}'.trim(), 100);
        final c = int.tryParse('${e[1]}') ?? 1;
        if (a.isNotEmpty) artists[a] = c.clamp(1, 100000);
        if (artists.length >= 30) break;
      }
      final songs = <Song>[];
      for (final e in (j['s'] as List? ?? const [])) {
        if (e is! List || e.length < 2) continue;
        final a = _cut('${e[0]}'.trim(), 150), t = _cut('${e[1]}'.trim(), 150);
        if (t.isEmpty) continue;
        final v = e.length > 2 ? '${e[2]}'.trim() : '';
        songs.add(Song(
          title: t,
          artist: a,
          videoId: RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(v) ? v : '',
          query: '$a $t'.trim(),
        ));
        if (songs.length >= 25) break;
      }
      if (artists.isEmpty && songs.isEmpty) return null;
      return FriendTaste(_cut('${j['n'] ?? 'Un amigo'}'.trim(), 40), artists, songs);
    } catch (e) {
      AppLog.w('taste_blend', e);
      return null;
    }
  }

  /// Afinidad: parecido (coseno) entre cuánto escucha cada uno a cada
  /// artista, con raíz para que un artista repetido mil veces no lo decida
  /// todo. 0 sin nada en común, 100 con el mismo gusto.
  static int affinity(Map<String, int> mine, Map<String, int> theirs) {
    if (mine.isEmpty || theirs.isEmpty) return 0;
    final a = {for (final e in mine.entries) BlockService.normName(e.key): sqrt(e.value)};
    final b = {for (final e in theirs.entries) BlockService.normName(e.key): sqrt(e.value)};
    var dot = 0.0;
    a.forEach((k, v) => dot += v * (b[k] ?? 0));
    double norm(Map<String, double> m) =>
        sqrt(m.values.fold<double>(0, (s, v) => s + v * v));
    final d = norm(a) * norm(b);
    if (d == 0) return 0;
    // El coseno casi nunca pasa de 0,6 entre dos personas: se estira para
    // que 0,6 ya se lea como 100 %.
    return (min(1.0, dot / d / 0.6) * 100).round();
  }

  static List<String> shared(Map<String, int> mine, Map<String, int> theirs) {
    final b = {for (final k in theirs.keys) BlockService.normName(k): theirs[k]!};
    final out = [
      for (final e in mine.entries)
        if (b.containsKey(BlockService.normName(e.key))) e.key,
    ];
    out.sort((x, y) => ((mine[y]! + (b[BlockService.normName(y)] ?? 0)))
        .compareTo(mine[x]! + (b[BlockService.normName(x)] ?? 0)));
    return out;
  }

  /// Lista de los dos: primero lo de artistas en común, luego alternando
  /// una tuya y una suya. Sin repetir, hasta 40.
  static List<Song> mix(List<Song> mine, List<Song> theirs, List<String> common) {
    final c = {for (final a in common) BlockService.normName(a)};
    bool isCommon(Song s) => c.contains(BlockService.normName(s.artist));
    final seen = <String>{};
    final out = <Song>[];
    void put(Song s) {
      if (out.length < 40 && seen.add(BlockService.songKeyOf(s.title, s.artist))) {
        out.add(s);
      }
    }
    for (final s in [...mine, ...theirs]) {
      if (isCommon(s)) put(s);
    }
    final n = max(mine.length, theirs.length);
    for (var i = 0; i < n; i++) {
      if (i < mine.length) put(mine[i]);
      if (i < theirs.length) put(theirs[i]);
    }
    return out;
  }

  static Blend blend(Map<String, int> myArtists, List<Song> mySongs, FriendTaste f) {
    final sh = shared(myArtists, f.artists);
    return Blend(affinity(myArtists, f.artists), sh, mix(mySongs, f.songs, sh));
  }

  /// Tus artistas y canciones más escuchados de los últimos 90 días.
  static Future<(Map<String, int>, List<Song>)> mine() async {
    final plays = await StatsService.instance.plays(days: 90);
    final artists = {
      for (final c in StatsService.topArtists(plays, n: 30)) c.name: c.count,
    };
    final songs = <Song>[
      for (final c in StatsService.topSongs(plays, n: 25))
        if (c.sample != null)
          Song(
            title: c.sample!.title,
            artist: c.sample!.artist,
            videoId: c.sample!.videoId,
            image: c.sample!.image,
          ),
    ];
    return (artists, songs);
  }
}
