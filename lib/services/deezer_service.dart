import 'text_norm.dart';
import '../models/song.dart';
import 'data_saver.dart';
import 'block_service.dart';
import 'app_log.dart';

class RadioResult {
  final String artistName;
  final List<String> similar;
  final List<Song> tracks;

  RadioResult({
    required this.artistName,
    required this.similar,
    required this.tracks,
  });
}

/// Usa la API pública de Deezer (sin clave) para armar una emisora:
/// canciones del artista y de artistas similares.
class DeezerService {
  static const String _base = 'https://api.deezer.com';

  /// El único cliente de la API de Deezer de la app (antes había tres):
  /// pasa por la caché de [DataSaver] y respeta el ahorro de datos.
  /// [path] empieza con «/» y puede traer su propia consulta.
  static Future<dynamic> api(String path,
      {Map<String, String>? query, Duration ttl = const Duration(hours: 12)}) {
    var uri = Uri.parse('$_base$path');
    if (query != null) uri = uri.replace(queryParameters: query);
    return DataSaver.instance.getJson(uri.toString(),
        headers: const {'User-Agent': 'RockPlay personal app'}, ttl: ttl);
  }

  Future<Map<String, dynamic>> _get(String path, Map<String, String> q,
      {Duration ttl = const Duration(hours: 12)}) async {
    final j = await api(path, query: q, ttl: ttl);
    return j as Map<String, dynamic>;
  }

  /// URL de la vista previa (30 s, mp3) de la mejor coincidencia en Deezer.
  Future<String?> previewUrl(String query) async {
    final q = query
        .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (q.isEmpty) return null;
    final j = await _get('/search', {'q': q, 'limit': '5'},
        ttl: const Duration(minutes: 20));
    final data = (j['data'] as List?) ?? <dynamic>[];
    for (final t in data) {
      if (t is Map) {
        final p = t['preview'];
        if (p is String && p.isNotEmpty) return p;
      }
    }
    return null;
  }

  /// Sugerencias mientras escribes: artistas y canciones (máx. 8).
  /// Cada entrada es el texto que se buscará.
  Future<List<String>> suggest(String query) async {
    final q = query.trim();
    if (q.length < 2) return const <String>[];
    final out = <String>[];
    final seen = <String>{};
    void add(String v) {
      final t = v.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) out.add(t);
    }

    try {
      final a = await _get('/search/artist', {'q': q, 'limit': '3'},
          ttl: const Duration(hours: 6));
      for (final x in (a['data'] as List?) ?? <dynamic>[]) {
        if (x is Map && x['name'] is String) add(x['name'] as String);
      }
    } catch (e) { AppLog.w('deezer_service', e); }
    try {
      final t = await _get('/search', {'q': q, 'limit': '6'},
          ttl: const Duration(hours: 6));
      for (final x in (t['data'] as List?) ?? <dynamic>[]) {
        if (x is Map && x['title'] is String && x['artist'] is Map) {
          add('${x['artist']['name']} - ${x['title']}');
        }
      }
    } catch (e) { AppLog.w('deezer_service', e); }
    return out.take(8).toList();
  }

  /// Portada de la mejor coincidencia (vacía si no hay).
  /// Artista real de una canción por su título (para videos subidos por
  /// canales que no son del artista). null si no hay coincidencia clara.
  Future<String?> artistForTitle(String title) async {
    String n(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9áéíóúñü ]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final t = n(title);
    if (t.length < 2) return null;
    try {
      final j = await _get('/search', {'q': 'track:"$t"', 'limit': '5'},
          ttl: const Duration(days: 30));
      for (final e in (j['data'] as List?) ?? <dynamic>[]) {
        if (e is! Map) continue;
        if (n((e['title'] ?? '').toString()) != t) continue;
        final a = e['artist'];
        final name = a is Map ? (a['name'] ?? '').toString() : '';
        if (name.isNotEmpty) return name;
      }
      // Respaldo: búsqueda libre; vale si el título de Deezer empieza igual
      // («Sonnet» ↔ «Sonnet (Remastered 2016)»).
      final j2 = await _get('/search', {'q': t, 'limit': '5'},
          ttl: const Duration(days: 30));
      // Solo si todos los resultados que coinciden son del mismo artista:
      // «Creep» (Radiohead, TLC, STP) es ambiguo y no se adivina.
      final names = <String, String>{};
      for (final e in (j2['data'] as List?) ?? <dynamic>[]) {
        if (e is! Map) continue;
        final dt = n((e['title'] ?? '').toString());
        if (!(dt == t || dt.startsWith('$t ') || t.startsWith('$dt '))) continue;
        final a = e['artist'];
        final name = a is Map ? (a['name'] ?? '').toString() : '';
        if (name.isNotEmpty) names[n(name)] = name;
      }
      if (names.length == 1) return names.values.first;
    } catch (e) { AppLog.w('deezer_service', e); }
    return null;
  }

  /// Portada validada: la de la canción [title] de [artist] en Deezer, solo
  /// si el artista coincide (no el primer resultado a ciegas).
  Future<String> coverForTrack(String artist, String title) async {
    final na = norm(artist), nt = norm(title);
    if (na.isEmpty || nt.isEmpty) return '';
    final clean = title.replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ').trim();
    final j = await _get('/search',
        {'q': 'artist:"$artist" track:"$clean"', 'limit': '15'},
        ttl: const Duration(days: 30));
    // Deezer suele dar primero recopilatorios («Nu Rock», «Best of 2000s»):
    // se puntúa cada resultado y gana el disco propio con título exacto.
    var best = '';
    var bestScore = -1 << 30;
    var i = 0;
    for (final e in (j['data'] as List?) ?? <dynamic>[]) {
      i++;
      if (e is! Map || e['album'] is! Map) continue;
      final ea = norm('${(e['artist'] as Map?)?['name'] ?? ''}');
      final et = norm('${e['title'] ?? ''}');
      if (ea != na && !ea.contains(na) && !na.contains(ea)) continue;
      if (!et.startsWith(nt) && !nt.startsWith(et)) continue;
      final album = e['album'] as Map;
      final c = '${album['cover_big'] ?? album['cover_medium'] ?? ''}';
      if (c.isEmpty) continue;
      final score = (ea == na ? 20 : 0) +
          (et == nt ? 20 : 0) -
          (isCompilation('${album['title'] ?? ''}', artist) ? 50 : 0) -
          i; // a igualdad, el orden de Deezer
      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }
    return best;
  }

  static final RegExp _comp = RegExp(
      r'\b(hits?|best of|greatest|collection|colecci[oó]n|now|vol\.?|volume|anthems?|essentials?|classics|cl[aá]sicos|the very best|compilation|various|mix(es)?|playlist|top \d+|\d+s|años \d+|80s|90s|00s|rock|nu rock|workout|party|fiesta|summer|verano)\b',
      caseSensitive: false);

  /// ¿El álbum [album] parece un recopilatorio y no un disco de [artist]?
  static bool isCompilation(String album, String artist) {
    final a = album.trim();
    if (a.isEmpty) return false;
    // Un disco homónimo («Rock» de una banda llamada así) no cuenta.
    if (norm(a).contains(norm(artist)) && norm(artist).length > 3) {
      return false;
    }
    return _comp.hasMatch(a);
  }

  /// Normaliza para comparar nombres: minúsculas, sin «The», sin lo que va
  /// entre paréntesis y sin signos.
  static String norm(String s) => TextNorm.key(s);

  static bool sameArtist(String a, String b) {
    final x = norm(a), y = norm(b);
    if (x.isEmpty || y.isEmpty) return false;
    return x == y || x.contains(y) || y.contains(x);
  }

  static bool sameTitle(String a, String b) {
    final x = norm(a), y = norm(b);
    if (x.isEmpty || y.isEmpty) return false;
    return x == y || x.startsWith(y) || y.startsWith(x);
  }

  /// La canción tal como está en Deezer (nombres bien escritos y portada),
  /// o null si Deezer respondió y no existe. Si Deezer no responde, lanza
  /// la excepción: así quien llama no descarta canciones a ciegas.
  Future<Song?> matchTrack(String artist, String title) async {
    final clean =
        title.replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ').trim();
    // Versiones alternativas (en vivo, acústica, demo…) solo si se pidieron:
    // antes valía la primera que apareciera.
    final wantAlt = altVersion.hasMatch(title);
    for (final q in [
      'artist:"$artist" track:"$clean"',
      '$artist $clean',
    ]) {
      final j = await _get('/search', {'q': q, 'limit': '10'},
          ttl: const Duration(days: 30));
      Map? best;
      var bestScore = -1;
      for (final e in (j['data'] as List?) ?? const []) {
        if (e is! Map) continue;
        final ea = '${(e['artist'] as Map?)?['name'] ?? ''}';
        final et = '${e['title'] ?? ''}';
        if (!sameArtist(ea, artist) || !sameTitle(et, clean)) continue;
        final al = e['album'];
        final alt = altVersion.hasMatch(et) ||
            altVersion.hasMatch(al is Map ? '${al['title'] ?? ''}' : '');
        if (alt && !wantAlt) continue;
        var score = 0;
        if (TextNorm.fold(et) == TextNorm.fold(title)) score += 2;
        if (TextNorm.fold(et) == TextNorm.fold(clean)) score += 1;
        if (score > bestScore) {
          best = e;
          bestScore = score;
        }
      }
      if (best != null) {
        final ea = '${(best['artist'] as Map?)?['name'] ?? ''}';
        final et = '${best['title'] ?? ''}';
        final al = best['album'];
        return Song(
          title: et,
          artist: ea,
          album: al is Map ? '${al['title'] ?? ''}' : '',
          image: al is Map ? '${al['cover_medium'] ?? ''}' : '',
          query: '$ea $et',
        );
      }
    }
    return null;
  }

  /// Versiones que no son la de estudio.
  static final RegExp altVersion = RegExp(
      r'\b(live|en vivo|ao vivo|acoustic|acústic[oa]|unplugged|demo|session|sessions|remix|karaoke|instrumental|rehearsal)\b',
      caseSensitive: false);

  /// ¿Existe en Deezer la canción [title] de [artist]?
  Future<bool> trackExists(String artist, String title) async {
    try {
      final j = await _get('/search',
          {'q': 'artist:"$artist" track:"$title"', 'limit': '3'},
          ttl: const Duration(days: 30));
      return ((j['data'] as List?) ?? const []).isNotEmpty;
    } catch (err) {
      AppLog.w('deezer_service', err);
      return false;
    }
  }

  /// BPM de una canción (0 si Deezer no lo sabe).
  Future<double> bpm(String artist, String title) async {
    try {
      final j = await _get('/search',
          {'q': 'artist:"$artist" track:"$title"', 'limit': '1'},
          ttl: const Duration(days: 60));
      final l = (j['data'] as List?) ?? const [];
      if (l.isEmpty) return 0;
      final t = await _get('/track/${(l.first as Map)['id']}', const {},
          ttl: const Duration(days: 60));
      return ((t['bpm'] as num?) ?? 0).toDouble();
    } catch (err) {
      AppLog.w('deezer_service', err);
      return 0;
    }
  }

  Future<String> coverFor(String query) async {
    final q = query
        .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (q.isEmpty) return '';
    final j = await _get('/search', {'q': q, 'limit': '3'});
    for (final t in (j['data'] as List?) ?? <dynamic>[]) {
      if (t is Map && t['album'] is Map) {
        final c = (t['album']['cover_medium'] ?? '') as String;
        if (c.isNotEmpty) return c;
      }
    }
    return '';
  }

  List<Song> _tracks(Map<String, dynamic> json) {
    final out = <Song>[];
    final data = (json['data'] as List?) ?? <dynamic>[];
    for (final t in data) {
      if (t is! Map<String, dynamic>) continue;
      final title = (t['title'] ?? '') as String;
      final artistMap = t['artist'];
      final artist = artistMap is Map ? (artistMap['name'] ?? '') as String : '';
      final albumMap = t['album'];
      final image =
          albumMap is Map ? (albumMap['cover_medium'] ?? '') as String : '';
      if (title.isEmpty) continue;
      final song = Song(
        title: title,
        artist: artist,
        image: image,
        query: '$artist $title',
        durationMs: ((t['duration'] as num?) ?? 0).toInt() * 1000,
      );
      // Artistas bloqueados y canciones sueltas que no quieres oír.
      if (BlockService.instance.isBlockedSong(song)) continue;
      out.add(song);
    }
    return out;
  }

  /// Para seguir cuando se acaba la cola: la «radio» de Deezer del
  /// artista (canciones suyas y de parecidos), sin repetir lo que ya
  /// estaba en la cola ([skip] = claves de BlockService.songKeyOf).
  Future<List<Song>> continueAfter(String name,
      {Set<String> skip = const {}, int take = 25}) async {
    await BlockService.instance.ensureLoaded();
    final found = await _get('/search/artist', {'q': name, 'limit': '1'});
    final list = (found['data'] as List?) ?? <dynamic>[];
    if (list.isEmpty) return <Song>[];
    final id = (list.first as Map<String, dynamic>)['id'].toString();
    final radio = _tracks(await _get('/artist/$id/radio', {'limit': '60'},
        ttl: const Duration(minutes: 30)));
    final seen = <String>{...skip};
    final out = <Song>[];
    final perArtist = <String, int>{};
    for (final s in radio..shuffle()) {
      if (!seen.add(BlockService.songKeyOf(s.title, s.artist))) continue;
      // Variedad: máximo 3 por artista.
      final a = BlockService.normName(s.artist);
      if ((perArtist[a] ?? 0) >= 3) continue;
      perArtist[a] = (perArtist[a] ?? 0) + 1;
      out.add(s);
      if (out.length >= take) break;
    }
    return out;
  }

  /// Solo nombre oficial + artistas parecidos (2 peticiones, rápido).
  Future<RadioResult?> similarOnly(String name) async {
    final found = await _get('/search/artist', {'q': name, 'limit': '1'});
    final list = (found['data'] as List?) ?? <dynamic>[];
    if (list.isEmpty) return null;
    final artist = list.first as Map<String, dynamic>;
    final id = artist['id'].toString();
    final names = <String>[];
    final ids = <String>[];
    final self = (artist['name'] ?? name).toString().toLowerCase();
    try {
      final rel = await _get('/artist/$id/related', {'limit': '50'});
      for (final a in (rel['data'] as List?) ?? <dynamic>[]) {
        if (a is Map<String, dynamic> && a['name'] != null) {
          names.add(a['name'] as String);
          ids.add(a['id'].toString());
        }
      }
    } catch (e) { AppLog.w('deezer_service', e); }
    // Parecidos de los parecidos: más variedad de artistas.
    final extra = await Future.wait([
      for (final rid in ids.take(16))
        () async {
          try {
            final r = await _get('/artist/$rid/related', {'limit': '30'});
            return [
              for (final a in (r['data'] as List?) ?? <dynamic>[])
                if (a is Map<String, dynamic> && a['name'] != null)
                  a['name'] as String,
            ];
          } catch (err) {
            AppLog.w('deezer_service', err);
            return <String>[];
          }
        }(),
    ]);
    final seen = <String>{self, ...names.map((n) => n.toLowerCase())};
    for (final l in extra) {
      for (final n in l) {
        if (seen.add(n.toLowerCase())) names.add(n);
      }
    }
    return RadioResult(
      artistName: (artist['name'] ?? name) as String,
      similar: names,
      tracks: <Song>[],
    );
  }

  Future<RadioResult?> artistRadio(String name) async {
    final found = await _get('/search/artist', {'q': name, 'limit': '1'});
    final list = (found['data'] as List?) ?? <dynamic>[];
    if (list.isEmpty) return null;
    final artist = list.first as Map<String, dynamic>;
    final id = artist['id'].toString();
    final artistName = (artist['name'] ?? name) as String;

    Future<List<Song>> safeTracks(String path, String limit) async {
      try {
        return _tracks(await _get(path, {'limit': limit}));
      } catch (err) {
        AppLog.w('deezer_service', err);
        return <Song>[];
      }
    }

    // Todo en paralelo: radio + top del artista + artistas parecidos.
    final similarNames = <String>[];
    final similarIds = <String>[];
    try {
      final rel = await _get('/artist/$id/related', {'limit': '50'});
      for (final a in (rel['data'] as List?) ?? <dynamic>[]) {
        if (a is Map<String, dynamic> && a['name'] != null) {
          similarNames.add(a['name'] as String);
          similarIds.add(a['id'].toString());
        }
      }
    } catch (e) { AppLog.w('deezer_service', e); }

    final futures = <Future<List<Song>>>[
      safeTracks('/artist/$id/top', '50'),
      safeTracks('/artist/$id/radio', '100'),
      for (final sid in similarIds.take(25)) safeTracks('/artist/$sid/top', '25'),
    ];
    final lists = await Future.wait(futures);

    // Primero lo del artista; luego los parecidos. Sin duplicados.
    final seen = <String>{};
    final tracks = <Song>[];
    for (final l in lists) {
      for (final t in l) {
        final key = '${t.artist}|${t.title}'.toLowerCase();
        if (seen.add(key) && tracks.length < 500) tracks.add(t);
      }
    }

    return RadioResult(
      artistName: artistName,
      similar: similarNames,
      tracks: tracks,
    );
  }
}
