part of '../assistant_service.dart';

/// Listas sin IA: «Pon X» en el teléfono y las reglas simples por palabras.
/// Separado de assistant_service.dart solo para ordenar: mismo código.
extension _AssistantRules on AssistantService {
  /// «Pon X» donde X es un artista que la app conoce (tus artistas, tus
  /// bandas elegidas o el catálogo): sus canciones más populares, sin IA.
  Future<AssistantResult?> _onDevice(String text) async {
    final m = AssistantService._playCmd.firstMatch(text);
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

  Future<AssistantResult> _rules(String text) async {
    final t = text.toLowerCase();
    final artists = <String>[];
    String title = 'Mix del asistente';
    String reply = 'Sin IA disponible, armé esta lista con mis reglas simples.';
    // De qué lista vecina viene cada artista (para explicarlo sin mentir).
    var from = <String, String>{};

    for (final e in AssistantService._keywords.entries) {
      if (e.value.any(t.contains)) {
        final found = MixService.mood.where((x) => x.title == e.key);
        if (found.isEmpty) continue;
        final m = found.first;
        final p = MixService.moodPool(m);
        artists.addAll(p.artists);
        from = p.from;
        // Primero los del ánimo; los vecinos solo completan.
        _keepOrder = true;
        // La lista se llama como lo pediste («Melancólico», no «Tranquilo»).
        title = AssistantService._askedMood(text) ?? m.title;
        reply = 'Armé una lista "$title" para ti (modo reglas simples).';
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
          from = {};
          _keepOrder = false;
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
    final plain = AssistantService._plain(t);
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
        final k = AssistantService._plain(a.toLowerCase());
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
    return AssistantResult(reply, title, songs, 'Reglas simples', null,
        await AssistantService.rulesWhy(songs,
            title: title, named: named, from: from));
  }
}
