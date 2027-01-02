import 'skip_memory.dart';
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
import 'mode_catalog.dart';
import 'mood_mine.dart';
import 'stats_service.dart';
import 'taste_profile.dart';
import 'deezer_service.dart';
import 'library_service.dart';
import 'text_norm.dart';

part 'assistant/assistant_releases.dart';
part 'assistant/assistant_rules.dart';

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

  static String whyKey(Song s) => s.matchKey;
}

/// Cerebro del asistente: intenta Gemini, luego Groq y, si ninguno responde,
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
      final skipped = await SkipMemory.instance.recent();
      if (skipped.isNotEmpty) {
        b.write('Canciones que saltó hace poco (no las incluyas): ');
        b.writeln(skipped.join('; '));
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

  /// Forma del JSON que se le pide a Gemini.
  static const Map<String, dynamic> _schema = {
    'type': 'OBJECT',
    'properties': {
      'reply': {'type': 'STRING'},
      'title': {'type': 'STRING'},
      'songs': {
        'type': 'ARRAY',
        'items': {
          'type': 'OBJECT',
          'properties': {
            'artist': {'type': 'STRING'},
            'title': {'type': 'STRING'},
            'why': {'type': 'STRING'},
          },
          'required': ['artist', 'title'],
        },
      },
    },
    'required': ['reply', 'title', 'songs'],
  };

  /// Sin repetidas (por artista y título normalizados), en el mismo orden.
  static List<Song> dedupe(List<Song> songs) {
    final seen = <String>{};
    return [
      for (final s in songs)
        if (seen.add(songKey(s.artist, s.title))) s
    ];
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

  /// Pide la lista y la recorta al máximo configurado.
  Future<AssistantResult> ask(String text, List<AiMessage> history) async {
    await BlockService.instance.ensureLoaded();
    final mx = AiSettings.instance.maxSongs;
    final r = await _withYours(text, await _ask(text, history), mx);
    final songs = BlockService.instance.filter(r.songs);
    if (songs.length <= mx && songs.length == r.songs.length) return r;
    return AssistantResult(r.reply, r.title, songs.take(mx).toList(),
        r.source, r.note, r.why);
  }

  /// Botón de ánimo: primero canciones tuyas con ese ritmo (hasta un
  /// tercio de la lista), luego lo que armó la IA o las reglas.
  Future<AssistantResult> _withYours(
      String text, AssistantResult r, int mx) async {
    final mood = _askedMood(text);
    if (mood == null || r.songs.isEmpty) return r;
    final mine = await MoodMine.pick(mood, max: (mx / 3).round().clamp(5, 20));
    return mergeYours(r, mine, mx);
  }

  /// Une tus canciones (al principio) con la lista, sin repetir.
  static AssistantResult mergeYours(AssistantResult r, List<Song> mine, int mx) {
    if (mine.isEmpty) return r;
    final keys = {for (final s in mine) s.matchKey};
    final songs = [
      ...mine,
      for (final s in r.songs)
        if (!keys.contains(s.matchKey)) s
    ].take(mx).toList();
    return AssistantResult(r.reply, r.title, songs, r.source, r.note, {
      ...r.why,
      for (final s in mine)
        AssistantResult.whyKey(s): 'De tu música: tiene el ritmo de «${r.title}».',
    });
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
    // Como máximo 40 por pedido: 100 canciones con su explicación de una
    // vez tardaban más de lo que la IA alcanza a responder. El resto lo
    // agrega «Ampliar» (solo, si la lista quedó corta).
    final all = AiSettings.instance.maxSongs;
    final mx = all > maxPerAsk ? maxPerAsk : all;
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
          feature: AiFeature.asistente,
          budget: const Duration(seconds: 28),
          schema: _schema)),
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
          // Tras corregir los nombres con Deezer, dos distintas pueden ser
          // la misma canción: se quitan las repetidas.
          final confirmed = dedupe(v.$1);
          if (confirmed.length < 3 && v.$2 > 0) {
            // Deezer respondió y casi nada existe: esa respuesta no sirve
            // (antes se devolvía entera, con las inventadas).
            notes.add('${t.key}: canciones que no existen');
            AppLog.i('asistente', '${t.key}: ${v.$2} canciones inventadas; pruebo otra vía');
            continue;
          }
          if (confirmed.length >= 3) {
            list = confirmed;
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

  // ---------- Órdenes simples en el teléfono (assistant/assistant_rules.dart) ----------

  static final RegExp _playCmd = RegExp(
      r'^\s*(?:pon(?:me)?|reproduce|toca|quiero (?:oír|oir|escuchar)|dale play a)\s+(?:algo de |música de |musica de |lo mejor de |canciones de )?(.+?)\s*[.!]?\s*$',
      caseSensitive: false);

  // ---------- Reglas simples, sin IA (assistant/assistant_rules.dart) ----------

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

  /// Canciones que se le piden a la IA en cada pedido.
  static const int maxPerAsk = 40;

  /// Botones de ánimo del asistente: si se tocó uno, la lista lleva ese
  /// nombre aunque use los artistas de otro mix.
  static const List<String> _moodLabels = [
    'Con energía', 'Melancólico', 'Para concentrarme', 'De carretera',
    'Para bailar', 'Para entrenar',
  ];

  static String? _askedMood(String text) {
    final t = _plain(text.trim().toLowerCase());
    for (final l in _moodLabels) {
      if (_plain(l.toLowerCase()) == t) return l;
    }
    return null;
  }

  /// Minúsculas y sin tildes, conservando espacios.
  static String _plain(String s) => TextNorm.unaccent(s);

  /// Por qué va cada canción en una lista sin IA, con datos reales: si
  /// nombraste al artista, cuántas veces lo escuchaste esta semana, o qué
  /// pediste. No gasta IA.
  static Future<Map<String, String>> rulesWhy(List<Song> songs,
      {required String title,
      List<String> named = const [],
      Map<String, String> from = const {}}) async {
    final week = <String, int>{};
    try {
      for (final p in await StatsService.instance.plays(days: 7)) {
        final k = p.artist.toLowerCase().trim();
        if (k.isNotEmpty) week[k] = (week[k] ?? 0) + 1;
      }
    } catch (e) {
      AppLog.w('asistente', e);
    }
    return whyFor(songs, title: title, named: named, week: week, from: from);
  }

  /// La parte sin disco de [rulesWhy] (para las pruebas).
  static Map<String, String> whyFor(List<Song> songs,
      {required String title,
      List<String> named = const [],
      Map<String, int> week = const {},
      Map<String, String> from = const {}}) {
    final namedK = {for (final n in named) n.toLowerCase()};
    final out = <String, String>{};
    for (final s in songs) {
      final k = s.artist.toLowerCase().trim();
      final n = week[k] ?? 0;
      final String why;
      if (namedK.contains(k)) {
        why = 'Nombraste a ${s.artist}.';
      } else if (n >= 2) {
        why = 'Escuchaste a ${s.artist} $n veces esta semana.';
      } else if (title == 'Para descubrir') {
        why = 'Para descubrir: no lo has escuchado.';
      } else if (title.startsWith('Parecido a')) {
        why = '${title.replaceFirst('Parecido a', 'Suena parecido a')}.';
      } else if (from[k] != null && from[k] != title) {
        why = 'Artista de ${from[k]}, cercano a «$title».';
      } else if (title != 'Mix del asistente') {
        why = 'Encaja con «$title», lo que pediste.';
      } else {
        why = 'De tus artistas o de lo que más suena.';
      }
      out[AssistantResult.whyKey(s)] = why;
    }
    return out;
  }
}
