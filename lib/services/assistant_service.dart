import 'dart:convert';

import '../models/song.dart';
import 'ai_client.dart';
import 'app_log.dart';
import 'ai_settings.dart';
import 'block_service.dart';
import 'artist_info_service.dart';
import 'artist_pools.dart';
import 'general_catalog.dart';
import 'music_mode.dart';
import 'mix_service.dart';
import 'stats_service.dart';
import 'taste_profile.dart';
import 'deezer_service.dart';
import 'library_service.dart';
import 'text_norm.dart';

class AssistantResult {
  final String reply;
  final String title;
  final List<Song> songs;

  /// 'Groq', 'Gemini' o 'Reglas simples'.
  final String source;

  /// Avisos (por ejemplo, por qué falló un servicio).
  final String? note;

  /// Por qué eligió cada canción («artista|título» en minúsculas → frase).
  final Map<String, String> why;

  const AssistantResult(this.reply, this.title, this.songs, this.source,
      [this.note, this.why = const {}]);

  static String whyKey(Song s) =>
      '${s.artist.toLowerCase()}|${s.title.toLowerCase()}';
}

/// Cerebro del asistente: intenta Groq, luego Gemini y, si ninguno responde,
/// usa reglas simples con los mixes y artistas que ya conoce la app.
class AssistantService {
  AssistantService._();
  static final AssistantService instance = AssistantService._();

  static String get _system =>
      MusicModeService.profile.assistantIntro + _rules0;

  static const String _rules0 = '''
Reglas:
- Devuelve SOLO un objeto JSON con esta forma exacta: {"reply":"texto corto (máx. 2 frases)","title":"nombre corto de la lista, máx. 24 caracteres","songs":[{"artist":"...","title":"...","why":"por qué la elegiste, máx. 8 palabras"}]}
- Entre __MIN__ y __MAX__ canciones, todas distintas. Mezcla canciones conocidas con algunas menos conocidas que encajen con sus gustos.
- No repitas artistas más de 2 veces y no pongas dos canciones seguidas del mismo artista. No inventes canciones: si dudas de una, no la incluyas.
- Si la persona pide cambiar la lista anterior (más tranquilo, más pesado, solo en español...), ajusta según eso.
- Usa el contexto de gustos solo para personalizar; no lo recites.
- Solo versiones de estudio originales (nada en vivo, acústico, demo ni remix) salvo que la persona lo pida. El "why" habla de la canción, no de la versión.
''';

  Future<String> _context() async {
    await AiSettings.instance.load();
    // Tu gusto guardado: lo que escribiste va siempre; lo aprendido, solo
    // con «Aprender de lo que escucho».
    final taste = await TasteProfile.instance
        .forAssistant(learn: AiSettings.instance.learn);
    if (!AiSettings.instance.learn) return taste;
    final b = StringBuffer(taste);
    if (MusicModeService.general && PulsoPrefs.favGenres.value.isNotEmpty) {
      b.write('Géneros que más le gustan (úsalos como base cuando no pida uno): ');
      b.writeln(PulsoPrefs.favGenres.value.join(', '));
    }
    try {
      final plays = await StatsService.instance.plays(days: 60);
      final top = StatsService.topArtists(plays, n: 8);
      if (top.isNotEmpty) {
        b.write('Artistas que más escucha últimamente: ');
        b.writeln(top.map((e) => e.name).join(', '));
      }
      final fav = await MixService.personalArtists();
      if (fav.isNotEmpty) {
        b.write('Artistas de sus favoritos e historial: ');
        b.writeln(fav.take(12).join(', '));
      }
    } catch (e) { AppLog.w('assistant_service', e); }
    final h = DateTime.now().hour;
    final part = h < 6
        ? 'madrugada'
        : h < 12
            ? 'mañana'
            : h < 19
                ? 'tarde'
                : 'noche';
    b.write('Momento del día ahora: $part.');
    return b.toString();
  }

  /// ¿Pide música nueva? La IA no conoce lo reciente, así que se resuelve
  /// con datos reales de Deezer.
  static bool _wantsNew(String text) {
    final t = text.toLowerCase();
    final y = DateTime.now().year;
    return t.contains('lanzamiento') ||
        RegExp(r'(últimos|ultimos|pasados)\s+(\d+|dos|tres)\s+años').hasMatch(t) ||
        t.contains('estreno') ||
        t.contains('recién salid') ||
        t.contains('recien salid') ||
        t.contains('reciente') ||
        t.contains('$y') ||
        t.contains('${y - 1}');
  }

  /// ¿Pide descubrir («algo nuevo», «que no conozca»)? No es lo mismo que
  /// lanzamientos: es música nueva PARA la persona.
  static bool wantsDiscovery(String text) {
    final t = _plain(text);
    return RegExp(
            r'algo nuevo|cosas nuevas|musica nueva|bandas nuevas|artistas nuevos|'
            r'descubr|no conozc|no haya (oido|escuchado)|nunca he (oido|escuchado)|'
            r'diferente|sorprend|novedad|fuera de lo (comun|mismo)')
        .hasMatch(t);
  }

  /// Lo que ya escuchó: canciones («artista|título» normalizado) y
  /// artistas más oídos.
  Future<(Set<String>, List<String>)> _heard() async {
    final songs = <String>{};
    final artists = <String>[];
    try {
      final plays = await StatsService.instance.plays();
      for (final p in plays) {
        songs.add(songKey(p.artist, p.title));
      }
      artists.addAll(StatsService.topArtists(plays, n: 60).map((e) => e.name));
    } catch (e) { AppLog.w('assistant_service', e); }
    try {
      // Antes solo contaban las 30 bandas más tocadas: favoritos, historial
      // y tus bandas elegidas se colaban en «algo nuevo».
      artists.addAll(await MixService.personalArtists());
      for (final s in await LibraryService.instance.history()) {
        songs.add(songKey(s.artist, s.title));
        artists.add(s.artist);
      }
      for (final s in await LibraryService.instance.favorites()) {
        songs.add(songKey(s.artist, s.title));
        artists.add(s.artist);
      }
    } catch (e) { AppLog.w('assistant_service', e); }
    final seen = <String>{};
    final unique = [
      for (final a in artists)
        if (a.trim().isNotEmpty && seen.add(TextNorm.key(a))) a
    ];
    return (songs, unique);
  }

  static String songKey(String artist, String title) =>
      '${DeezerService.norm(artist)}|${DeezerService.norm(title)}';

  /// Comprueba en Deezer que cada canción exista y deja los nombres bien
  /// escritos. Quita solo las que Deezer dice que no existen; si Deezer no
  /// responde, la canción se queda como la dio la IA.
  Future<(List<Song>, int)> verify(List<Song> songs,
      {Future<Song?> Function(String artist, String title)? match}) async {
    final find = match ?? DeezerService().matchTrack;
    final out = List<Song?>.filled(songs.length, null);
    var removed = 0;
    // 10 consultas a la vez, siempre ocupadas (antes tandas de 6 que
    // esperaban a la más lenta). Deezer admite ~50 por cada 5 s.
    var next = 0;
    Future<void> worker() async {
      while (next < songs.length) {
        final k = next++;
        final s = songs[k];
        try {
          final m = await find(s.artist, s.title);
          if (m == null) {
            removed++;
            AppLog.i('asistente', 'No existe en Deezer: ${s.artist} - ${s.title}');
          } else {
            out[k] = m;
          }
        } catch (err) {
          AppLog.w('assistant_service', err);
          out[k] = s; // sin respuesta: se queda
        }
      }
    }

    await Future.wait([for (var w = 0; w < 10; w++) worker()]);
    return ([for (final s in out) if (s != null) s], removed);
  }

  Future<AssistantResult?> _releases(String text) async {
    try {
      final now = DateTime.now();
      var year = now.year;
      var last = now.year;
      final m = RegExp(r'20\d\d').firstMatch(text);
      if (m != null) {
        year = int.parse(m.group(0)!);
        last = year;
      }
      final r2 = RegExp(r'(\d+|dos|tres)\s+años').firstMatch(text.toLowerCase());
      if (r2 != null) {
        final w = r2.group(1)!;
        final n = w == 'dos' ? 2 : w == 'tres' ? 3 : (int.tryParse(w) ?? 1);
        if (n >= 2 && n <= 5) {
          year = now.year - (n - 1);
          last = now.year;
        }
      }
      final from = DateTime(year, 1, 1);
      final days = now.difference(from).inDays + 1;
      if (days < 1) return null;

      final names = <String>{};
      try {
        names.addAll(await MixService.personalArtists());
      } catch (e) { AppLog.w('assistant_service', e); }
      final pool = <String>{
        if (MusicModeService.general)
          for (final e in GeneralCatalog.pools.values) ...e
        else ...[
          for (final k in const ['Rock clásico', 'Rock en español'])
            ...?kMixArtistPools[k],
          for (final e in kMixArtistPools.values) ...e,
        ],
      }.toList()
        ..shuffle();
      names.addAll(pool.take(130));

      // Por tandas: Deezer limita las peticiones y, si se piden todas a la
      // vez, muchas fallan en silencio.
      final all = names.toList();
      var rel = <ReleaseItem>[];
      for (var i = 0; i < all.length && rel.length < 70; i += 10) {
        final part = await ArtistInfoService.instance
            .recentReleases(all.skip(i).take(10).toList(), days: days, max: 60);
        final have = {for (final r in rel) '${r.artist}|${r.album.title}'};
        for (final r in part) {
          if (have.add('${r.artist}|${r.album.title}')) rel.add(r);
        }
        if (i + 10 < all.length) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
        }
      }
      rel = [
        for (final r in rel)
          if (r.album.year != null &&
              r.album.year! >= year &&
              r.album.year! <= last)
            r
      ];
      // Sin reediciones, en vivo ni recopilatorios; máximo 2 discos por banda.
      final bad = RegExp(
          r'\blive\b|en vivo|reissue|remaster|anniversary|aniversario|deluxe|'
          r'greatest|best of|collection|box set|expanded|\bdemos?\b|karaoke|'
          r'tribute|instrumental|director|\bversion\b|\bremix',
          caseSensitive: false);
      final perArtist = <String, int>{};
      rel.shuffle();
      rel = [
        for (final r in rel)
          if (!bad.hasMatch(r.album.title) &&
              (perArtist[r.artist] = (perArtist[r.artist] ?? 0) + 1) <= 3)
            r
      ];
      if (rel.length < 3) return null;

      final songs = <Song>[];
      final seen = <String>{};
      for (var i = 0; i < rel.length && songs.length < AiSettings.instance.maxSongs; i += 6) {
        final chunk = rel.skip(i).take(6).toList();
        final lists = await Future.wait([
          for (final r in chunk)
            ArtistInfoService.instance
                .albumTracks(r.album, r.artist)
                .catchError((Object _) => <Song>[]),
        ]);
        for (final l in lists) {
          for (final s in l.take(4)) {
            if (!bad.hasMatch(s.title) &&
                seen.add('${s.artist}|${s.title}'.toLowerCase())) songs.add(s);
          }
        }
      }
      if (songs.length < 5) return null;
      return AssistantResult(
        'Estos son lanzamientos reales de ${year == last ? '$year' : '$year a $last'} de ${MusicModeService.profile.artists} que te pueden gustar.',
        year == last ? 'Lanzamientos $year' : 'Lanzamientos $year-$last',
        songs,
        'Deezer',
      );
    } catch (err) {
      AppLog.w('assistant_service', err);
      return null;
    }
  }

  /// Pide la lista y la recorta al máximo configurado.
  Future<AssistantResult> ask(String text, List<AiMessage> history) async {
    await BlockService.instance.ensureLoaded();
    final r = await _ask(text, history);
    final mx = AiSettings.instance.maxSongs;
    final songs = BlockService.instance.filter(r.songs);
    if (songs.length <= mx && songs.length == r.songs.length) return r;
    return AssistantResult(r.reply, r.title, songs.take(mx).toList(),
        r.source, r.note, r.why);
  }

  Future<AssistantResult> _ask(String text, List<AiMessage> history) async {
    await AiSettings.instance.load();
    var releaseFailed = false;
    if (_wantsNew(text)) {
      final r = await _releases(text);
      if (r != null) return r;
      releaseFailed = true;
    }
    // Órdenes simples («pon Soda Stereo»): se resuelven en el teléfono, al
    // instante y sin gastar cuota de IA.
    final quick = await _onDevice(text);
    if (quick != null) return quick;
    await AiSettings.instance.load();
    final ctx = await _context();
    final mx = AiSettings.instance.maxSongs;
    final base = _system
        .replaceAll('__MAX__', '$mx')
        .replaceAll('__MIN__', '${mx >= 40 ? mx - 10 : mx - 5}');
    final system = ctx.isEmpty
        ? base
        : MusicModeService.general
            ? '$base\nContexto (solo una pista menor: como máximo 3 canciones de estos artistas en toda la lista; el resto, de otros artistas y géneros):\n$ctx'
            : '$base\nContexto:\n$ctx';
    final discover = wantsDiscovery(text);
    var heardSongs = <String>{};
    var heardArtists = <String>[];
    var sys = system;
    if (discover) {
      final h = await _heard();
      heardSongs = h.$1;
      heardArtists = h.$2;
      final known = heardArtists.take(60).join(', ');
      // Sin la lista de «sus artistas» como gusto (antes la IA la tomaba
      // como sugerencia) y sin «mezcla canciones conocidas».
      final b0 = base.replaceAll(
          'Mezcla canciones conocidas con algunas menos conocidas que encajen con sus gustos.',
          'Todas de artistas que la persona NO escucha todavía.');
      sys = '$b0\nLa persona quiere DESCUBRIR música nueva para ella. '
          '${known.isEmpty ? '' : 'PROHIBIDO incluir a estos artistas que ya escucha (sirven solo para entender su estilo): $known. '}'
          'Elige artistas parecidos en sonido pero distintos, preferiblemente menos conocidos.';
    }
    final msgs = <AiMessage>[
      ...history.length > 6 ? history.sublist(history.length - 6) : history,
      AiMessage(true, text),
    ];

    final notes = <String>[
      if (releaseFailed)
        'No pude consultar lanzamientos reales; esta lista es de la IA y puede no ser tan reciente. Vuelve a pedirla en un momento.',
    ];
    final tries = <MapEntry<String, Future<String> Function()>>[
      MapEntry('Gemini', () => AiClient.instance.gemini(sys, msgs,
          feature: AiFeature.asistente, budget: const Duration(seconds: 28))),
      MapEntry('Groq', () => AiClient.instance.groq(sys, msgs,
          feature: AiFeature.asistente, budget: const Duration(seconds: 30))),
    ];
    for (final t in tries) {
      try {
        final raw = await t.value();
        final r = _parse(raw, t.key);
        if (r != null) {
          // Por qué de cada una, por canción normalizada (los nombres
          // pueden cambiar al corregirlos con Deezer).
          final whyN = <String, String>{
            for (final s in r.songs)
              if (r.why[AssistantResult.whyKey(s)] != null)
                songKey(s.artist, s.title): r.why[AssistantResult.whyKey(s)]!,
          };
          var list = r.songs;
          if (discover) {
            final before = list.length;
            list = [
              for (final s in list)
                if (!heardSongs.contains(songKey(s.artist, s.title))) s
            ];
            if (list.length < before) {
              AppLog.i('asistente', 'Algo nuevo: quité ${before - list.length} que ya escuchaste');
            }
          }
          final v = await verify(list);
          if (v.$1.length >= 3) {
            list = v.$1;
            if (discover) {
              // Con los nombres ya corregidos por Deezer.
              final n = [
                for (final s in list)
                  if (!heardSongs.contains(songKey(s.artist, s.title))) s
              ];
              if (n.length >= 3) list = n;
            }
            if (v.$2 > 0) {
              notes.add('Quité ${v.$2} ${v.$2 == 1 ? 'canción que no existe' : 'canciones que no existen'} en Deezer.');
            }
          }
          final songs = await _balance(list,
              limitKnown: discover ? heardArtists : null);
          final why = <String, String>{};
          for (final s in songs) {
            final w = whyN[songKey(s.artist, s.title)];
            if (w != null) why[AssistantResult.whyKey(s)] = w;
          }
          return AssistantResult(r.reply, r.title, songs, t.key,
              notes.isEmpty ? null : notes.join(' · '), why);
        }
        notes.add('${t.key}: respuesta no válida');
        AppLog.i('asistente', '${t.key}: respuesta no válida');
      } on AiFailure catch (e) {
        if (e.reason != 'sin clave') {
          notes.add(e.toString());
          AppLog.i('asistente', e.toString());
        }
      } catch (e, st) {
        notes.add('${t.key}: error inesperado');
        AppLog.e('asistente', e, st);
      }
    }
    final r = await _rules(text);
    return AssistantResult(r.reply, r.title, r.songs, 'Reglas simples',
        notes.isEmpty ? null : notes.join(' · '));
  }

  /// Máximo 2 canciones por artista y artistas intercalados (que no salgan
  /// tres seguidas del mismo). En «Todos los géneros», los artistas de tu
  /// historial ocupan como mucho 3 puestos, para no volver a lo mismo.
  Future<List<Song>> _balance(List<Song> songs,
      {List<String>? limitKnown}) async {
    final known = <String>{
      // «Algo nuevo»: los artistas que ya escucha, como mucho 3 puestos.
      for (final a in limitKnown ?? const <String>[]) TextNorm.key(a),
    };
    // «Algo nuevo»: como mucho 2 canciones de artistas que ya escucha.
    final cap = limitKnown != null ? 2 : 3;
    if (MusicModeService.general) {
      try {
        final plays = await StatsService.instance.plays(days: 60);
        known.addAll(StatsService.topArtists(plays, n: 8)
            .map((e) => TextNorm.key(e.name)));
        known.addAll(
            (await MixService.personalArtists()).map(TextNorm.key));
      } catch (e) { AppLog.w('assistant_service', e); }
    }
    final per = <String, int>{};
    var fromKnown = 0;
    final byArtist = <String, List<Song>>{};
    for (final s in songs) {
      final a = TextNorm.key(s.artist);
      if ((per[a] ?? 0) >= 2) continue;
      if (known.contains(a)) {
        if (fromKnown >= cap) continue;
        fromKnown++;
      }
      per[a] = (per[a] ?? 0) + 1;
      byArtist.putIfAbsent(a, () => []).add(s);
    }
    // Intercala: una de cada artista por vuelta, en el orden que dio la IA.
    final out = <Song>[];
    var round = 0;
    var added = true;
    while (added) {
      added = false;
      for (final l in byArtist.values) {
        if (round < l.length) {
          out.add(l[round]);
          added = true;
        }
      }
      round++;
    }
    return out.length >= 3 ? out : songs;
  }

  AssistantResult? _parse(String raw, String source) {
    try {
      final a = raw.indexOf('{');
      final z = raw.lastIndexOf('}');
      if (a < 0 || z <= a) return null;
      final j = jsonDecode(raw.substring(a, z + 1));
      final songs = <Song>[];
      final seen = <String>{};
      final why = <String, String>{};
      for (final e in (j['songs'] as List? ?? const [])) {
        if (e is! Map) continue;
        final artist = (e['artist'] ?? '').toString().trim();
        final title = (e['title'] ?? '').toString().trim();
        if (artist.isEmpty || title.isEmpty) continue;
        if (!seen.add('${artist.toLowerCase()}|${title.toLowerCase()}')) {
          continue;
        }
        final s = Song(title: title, artist: artist, query: '$artist $title');
        songs.add(s);
        final w = (e['why'] ?? '').toString().trim();
        if (w.isNotEmpty) why[AssistantResult.whyKey(s)] = w;
      }
      if (songs.length < 3) return null;
      final title = (j['title'] ?? '').toString().trim();
      final reply = (j['reply'] ?? '').toString().trim();
      return AssistantResult(
        reply.isEmpty ? 'Armé esta lista para ti.' : reply,
        title.isEmpty ? 'Lista del asistente' : title,
        songs,
        source,
        null,
        why,
      );
    } catch (err) {
      AppLog.w('assistant_service', err);
      return null;
    }
  }

  // ---------- Órdenes simples en el teléfono ----------

  static final RegExp _playCmd = RegExp(
      r'^\s*(?:pon(?:me)?|reproduce|toca|quiero (?:oír|oir|escuchar)|dale play a)\s+(?:algo de |música de |musica de |lo mejor de |canciones de )?(.+?)\s*[.!]?\s*$',
      caseSensitive: false);

  /// «Pon X» donde X es un artista que la app conoce (tus artistas, tus
  /// bandas elegidas o el catálogo): sus canciones más populares, sin IA.
  Future<AssistantResult?> _onDevice(String text) async {
    final m = _playCmd.firstMatch(text);
    if (m == null) return null;
    final want = m.group(1)!.trim().toLowerCase();
    if (want.isEmpty || want.split(' ').length > 5) return null;
    final known = <String>{
      ...await MixService.personalArtists(),
      ...await MixService.seedArtists(),
      for (final g in MixService.genre) ...g.artists,
    };
    String? name;
    for (final a in known) {
      if (a.toLowerCase() == want) {
        name = a;
        break;
      }
    }
    if (name == null) return null;
    try {
      final info = await ArtistInfoService.instance.artist(name);
      if (info == null) return null;
      final songs = await ArtistInfoService.instance.topTracks(info.id, info.name);
      if (songs.length < 3) return null;
      return AssistantResult('Listo: lo mejor de ${info.name}.',
          'Lo mejor de ${info.name}', songs, 'En el teléfono');
    } catch (err) {
      AppLog.w('assistant_service', err);
      return null;
    }
  }

  // ---------- Reglas simples (sin IA) ----------

  static const Map<String, List<String>> _keywords = {
    'Energía': ['energ', 'pesado', 'fuerte', 'animad', 'subir', 'metal'],
    'Fiesta': ['fiesta', 'rumba', 'bailar', 'baile', 'parche', 'farra'],
    'Para entrenar': ['entren', 'gym', 'gimnasio', 'correr', 'ejercicio'],
    'Para manejar': ['manej', 'carretera', 'viaje', 'conducir'],
    'Tranquilo': [
      'tranquil',
      'relaj',
      'calma',
      'melanc',
      'triste',
      'concentr',
      'estudi',
      'dormir',
      'lento',
      'suave'
    ],
    'Nostalgia': ['nostalg', 'clásic', 'clasic', 'viejo', 'recuerd', 'antigu'],
  };

  bool _keepOrder = false;

  /// Minúsculas y sin tildes, conservando espacios.
  static String _plain(String s) {
    const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
    const to = 'aaaaaeeeeiiiiooooouuuunc';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    return b.toString();
  }

  Future<AssistantResult> _rules(String text) async {
    final t = text.toLowerCase();
    final artists = <String>[];
    String title = 'Mix del asistente';
    String reply = 'Sin IA disponible, armé esta lista con mis reglas simples.';

    for (final e in _keywords.entries) {
      if (e.value.any(t.contains)) {
        final found = MixService.mood.where((x) => x.title == e.key);
        if (found.isEmpty) continue;
        final m = found.first;
        artists.addAll(MixService.pool(m));
        title = m.title;
        reply = 'Armé una lista "${m.title}" para ti (modo reglas simples).';
        break;
      }
    }
    if (MusicModeService.general) {
      // ¿Nombró un género? (salsa, vallenato, pop…)
      for (final g in MixService.genre) {
        final k = g.title.toLowerCase();
        if (RegExp('(^|[^a-záéíóúñ])${RegExp.escape(k)}(\$|[^a-záéíóúñ])').hasMatch(t) ||
            (k == 'reguetón' && (t.contains('regueton') || t.contains('urbano')))) {
          // El género manda sobre el ánimo.
          artists
            ..clear()
            ..addAll(MixService.pool(g));
          title = g.title;
          reply = 'Armé una lista de ${g.title.toLowerCase()} (modo reglas simples).';
          break;
        }
      }
    } else if (t.contains('español') || t.contains('espanol')) {
      artists.addAll(kMixArtistPools['Rock en español'] ?? const <String>[]);
      title = 'Rock en español';
      reply = 'Armé una lista de rock en español (modo reglas simples).';
    }
    // Sin IA también se entiende el género, la década y los artistas que
    // nombres («rock de los 80 como Soda Stereo»). Se compara sin tildes.
    final plain = _plain(t);
    if (!MusicModeService.general) {
      const syn = {
        'Heavy metal': ['metal', 'heavy'],
        'Punk rock': ['punk'],
        'Grunge y 90s': ['grunge'],
        'Alternativo 2000s': ['alternativ'],
        'Baladas rock': ['balada', 'romantic', 'de amor'],
        'Hard rock': ['hard rock'],
        'Indie y brit': ['indie', 'brit'],
      };
      for (final e in syn.entries) {
        if (e.value.any(plain.contains)) {
          artists.addAll(kMixArtistPools[e.key] ?? const <String>[]);
          if (title == 'Mix del asistente') title = e.key;
          reply = 'Armé una lista de ${e.key.toLowerCase()} (modo reglas simples).';
        }
      }
      // Décadas solo con contexto («los 80», «años 80», «80s», «1980»,
      // «ochentas»), no «dame 80 canciones».
      const decades = {
        'Rock clásico': ['60', '70'],
        'Rock 80s': ['80'],
        'Grunge y 90s': ['90'],
        'Alternativo 2000s': ['2000'],
      };
      const words = {
        '60': 'sesenta',
        '70': 'setenta',
        '80': 'ochenta',
        '90': 'noventa',
        '2000': 'dos mil',
      };
      for (final e in decades.entries) {
        for (final d in e.value) {
          final re = RegExp('(los|las|anos|de|del|decada de)\\s+(19)?$d\\b'
              '|\\b(19)?${d}s\\b|\\b19$d\\b|${words[d]}');
          if (d == '2000'
              ? RegExp(r'\b2000s?\b|dos mil').hasMatch(plain) &&
                  !RegExp(r'2000\s+canciones').hasMatch(plain)
              : re.hasMatch(plain)) {
            artists.addAll(kMixArtistPools[e.key] ?? const <String>[]);
            if (title == 'Mix del asistente') title = e.key;
            reply = 'Armé una lista de ${e.key.toLowerCase()} (modo reglas simples).';
          }
        }
      }
    }
    final pools = MusicModeService.general
        ? GeneralCatalog.pools
        : kMixArtistPools;
    final named = <String>[];
    // Nombres escritos de otra forma.
    const alias = {
      'acdc': 'AC/DC',
      'ac dc': 'AC/DC',
      'guns n roses': "Guns N' Roses",
      'guns and roses': "Guns N' Roses",
      'u2': 'U2',
      'rhcp': 'Red Hot Chili Peppers',
      'gnr': "Guns N' Roses",
    };
    for (final e in alias.entries) {
      if (RegExp('(^|[^a-z0-9])${RegExp.escape(e.key)}(\$|[^a-z0-9])')
          .hasMatch(plain)) {
        named.add(e.value);
      }
    }
    // Nombres que también son palabras comunes: solo cuentan con contexto
    // («como La Ley», «tipo Chicago»).
    const ambiguous = {
      'la ley', 'los secretos', 'america', 'chicago', 'sumo', 'callejeros',
      'queen', 'kansas', 'boston', 'europe', 'yes', 'heart', 'live', 'bush',
      'free', 'genesis', 'cream', 'poison', 'tool', 'garbage', 'extreme',
      'survivor', 'journey', 'toto', 'rush', 'muse', 'blur', 'pulp',
    };
    final seenNamed = <String>{...named.map((x) => x.toLowerCase())};
    for (final l in pools.values) {
      for (final a in l) {
        final k = _plain(a.toLowerCase());
        if (k.length < 3 || seenNamed.contains(a.toLowerCase())) continue;
        final esc = RegExp.escape(k);
        final ok = ambiguous.contains(k)
            ? RegExp('(como|tipo|estilo|parecid[oa]s? a|de|onda)\\s+$esc(\$|[^a-z0-9])')
                .hasMatch(plain)
            : RegExp('(^|[^a-z0-9])$esc(\$|[^a-z0-9])').hasMatch(plain);
        if (ok) {
          named.add(a);
          seenNamed.add(a.toLowerCase());
        }
      }
    }
    if (named.isNotEmpty) {
      // Los nombrados van seguro (primero) y luego los de sus mismas listas.
      final similar = <String>[
        for (final l in pools.values)
          if (l.any(named.contains)) ...l
      ]..shuffle();
      artists
        ..removeWhere(named.contains)
        ..shuffle();
      final rest = <String>{...similar.take(20), ...artists.take(10)}
        ..removeAll(named);
      artists
        ..clear()
        ..addAll([...named, ...rest]);
      _keepOrder = true;
      if (title == 'Mix del asistente' || named.length == 1) {
        title = 'Parecido a ${named.take(2).join(' y ')}';
      }
      reply = 'Armé «$title» con artistas parecidos (modo reglas simples).';
    }
    if (t.contains('nuev') || t.contains('descubr') || t.contains('algo diferente')) {
      // Descubrir = artistas que NO escuchas (antes agregaba los de siempre).
      final mine = {
        for (final a in await MixService.personalArtists()) a.toLowerCase()
      };
      final pools = MusicModeService.general
          ? GeneralCatalog.pools.values
          : kMixArtistPools.values;
      final fresh = <String>{
        for (final l in pools)
          for (final a in l)
            if (!mine.contains(a.toLowerCase())) a
      }.toList()
        ..shuffle();
      artists
        ..removeWhere((a) => mine.contains(a.toLowerCase()))
        ..addAll(fresh.take(25));
      title = 'Para descubrir';
    }
    if (artists.isEmpty) {
      final personal = await MixService.personalArtists();
      artists.addAll(personal);
      artists.addAll(MusicModeService.general
          ? (GeneralCatalog.pools['Pop latino'] ?? const <String>[])
          : (kMixArtistPools['Rock clásico'] ?? const <String>[]));
      title = 'Mix del asistente';
    }
    final uniq = <String>{...artists}.toList();
    var songs = <Song>[];
    final keep = _keepOrder;
    _keepOrder = false;
    await for (final l in MixService.buildMix(uniq,
        pick: AiSettings.instance.maxSongs < 40 ? AiSettings.instance.maxSongs : 40,
        perArtist: 3,
        keepOrder: keep)) {
      songs = l;
    }
    return AssistantResult(reply, title, songs, 'Reglas simples');
  }
}
