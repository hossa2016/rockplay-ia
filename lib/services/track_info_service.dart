import 'text_norm.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient;

class TrackInfo {
  final String title;
  final String artist;
  final String album;
  final int? year;
  final String genre;
  final String artwork; // URL cuadrada grande ('' si no hay)
  const TrackInfo({
    required this.title,
    required this.artist,
    this.album = '',
    this.year,
    this.genre = '',
    this.artwork = '',
  });

  /// "1992 · Rock · Álbum" (solo lo que exista).
  String get meta => [
        if (year != null) '$year',
        if (genre.isNotEmpty) genre,
        if (album.isNotEmpty) album,
      ].join(' · ');
}

/// Datos de la canción (nombre limpio, artista, álbum, año, género, carátula)
/// desde iTunes Search: gratis y sin clave.
class TrackInfoService {
  TrackInfoService._();
  static final TrackInfoService instance = TrackInfoService._();

  final Map<String, TrackInfo?> _cache = <String, TrackInfo?>{};

  static String _clean(String s) => s
      .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
      .replaceAll(
          RegExp(
              r'\b(official|oficial|video|vídeo|audio|lyrics?|letra|hd|hq|4k|remaster(ed)?|music|topic|vevo|sub|español)\b',
              caseSensitive: false),
          ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final RegExp _variant = RegExp(
      r'\b(remix|mix|live|en vivo|ao vivo|version|versión|demo|acoustic|acústic[oa]|edit|instrumental|karaoke|unplugged|session|commentary|interview|track by track)\b',
      caseSensitive: false);

  /// Paréntesis que son ruido y no parte del nombre.
  static final RegExp _noise = RegExp(
      r'\b(remaster(ed)?|official|oficial|video|vídeo|audio|lyrics?|letra|hd|hq|4k|mono|stereo|edit|single|radio|bonus|deluxe|explicit|clean|feat\.?|ft\.?|with)\b|^\s*\d{4}\s*$',
      caseSensitive: false);

  /// Géneros de catálogo que no describen la canción (pistas de comentario,
  /// entrevistas…): mejor no mostrar nada.
  static final RegExp _badGenre = RegExp(
      r'spoken|comedy|audiobook|podcast|karaoke|fitness|children|holiday',
      caseSensitive: false);

  /// Quita «(Remastered 2004)», «[Official Video]», « - Single Version»…
  /// pero conserva lo que es parte del nombre: «S.O.S. (Sawed off Shotgun)».
  static String cleanTitle(String t) {
    final c = t
        .replaceAllMapped(RegExp(r'\s*[\[\(]([^\]\)]*)[\]\)]'),
            (m) => _noise.hasMatch(m[1] ?? '') || _variant.hasMatch(m[1] ?? '')
                ? ''
                : m[0]!)
        .replaceAll(RegExp(r'\s+[-–]\s+.*(remaster|version|versión|mono|stereo|edit).*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return c.isEmpty ? t : c;
  }

  static String _norm(String s) => TextNorm.words(s);

  Future<TrackInfo?> fetch(String artist, String title,
      {bool throwOnError = false}) async {
    var a = _clean(artist);
    var t = title;
    final i = t.indexOf(' - ');
    if (i > 0) {
      final fromTitle = _clean(t.substring(0, i));
      if (fromTitle.isNotEmpty && fromTitle.length <= 40) a = fromTitle;
      t = t.substring(i + 3);
    }
    t = _clean(t);
    if (t.isEmpty) return null;
    final key = '${_norm(a)}|${_norm(t)}';
    if (_cache.containsKey(key)) return _cache[key];
    TrackInfo? res;
    try {
      res = await _search(a, t);
    } catch (e) {
      if (throwOnError) rethrow; // quien llama distingue error de «no hay»
      return null; // error de red: se reintenta la próxima vez
    }
    _cache[key] = res;
    return res;
  }

  Future<TrackInfo?> _search(String artist, String track) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final url =
          'https://itunes.apple.com/search?media=music&entity=song&limit=15&term=${Uri.encodeQueryComponent('$artist $track')}';
      final req =
          await c.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 8));
      final resp = await req.close().timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final body = await resp.transform(utf8.decoder).join();
      final data = jsonDecode(body);
      final list = data is Map ? data['results'] : null;
      if (list is! List) return null;
      final na = _norm(artist), nt = _norm(track);
      final wantVariant = _variant.hasMatch(track);
      Map<String, dynamic>? best;
      DateTime? bestDate;
      var bestTier = 99;
      for (final e in list) {
        if (e is! Map<String, dynamic>) continue;
        final rawT = (e['trackName'] as String?) ?? '';
        final ra = _norm((e['artistName'] as String?) ?? '');
        final rt = _norm(rawT);
        if (ra.isEmpty || rt.isEmpty) continue;
        final artistOk = ra.contains(na) || na.contains(ra);
        final trackOk = rt == nt || rt.startsWith(nt) || nt.startsWith(rt);
        if (!artistOk || !trackOk) continue;
        // Un remix, en vivo o demo no es la canción que suena (salvo que
        // se haya pedido así): antes «Mr. Brightside (… Remix)» ganaba.
        if (!wantVariant && _variant.hasMatch(rawT)) continue;
        // Pistas de comentario o entrevista (género «Spoken Word»).
        if (_badGenre.hasMatch((e['primaryGenreName'] as String?) ?? '')) {
          continue;
        }
        final tier = rt == nt ? 0 : 1; // título exacto primero
        final d = DateTime.tryParse((e['releaseDate'] as String?) ?? '');
        // Entre las coincidencias, la más antigua suele ser el disco original.
        if (best == null ||
            tier < bestTier ||
            (tier == bestTier &&
                d != null &&
                (bestDate == null || d.isBefore(bestDate)))) {
          bestDate = d ?? (tier < bestTier ? null : bestDate);
          best = e;
          bestTier = tier;
        }
      }
      if (best == null) return null;
      var art = (best['artworkUrl100'] as String?) ?? '';
      if (art.isNotEmpty) art = art.replaceAll('100x100bb', '600x600bb');
      return TrackInfo(
        title: cleanTitle((best['trackName'] as String?) ?? track),
        artist: (best['artistName'] as String?) ?? artist,
        album: ((best['collectionName'] as String?) ?? '')
            .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
            .replaceAll(RegExp(r'\s*[-–]\s*(Single|EP)$'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
        year: bestDate?.year,
        genre: (best['primaryGenreName'] as String?) ?? '',
        artwork: art,
      );
    } finally {
      c.close(force: true);
    }
  }
}
