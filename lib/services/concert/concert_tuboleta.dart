part of '../concert_service.dart';

/// TuBoleta: lee la cartelera pública (conciertos y festivales) tal como la
/// publica la boletería. Fecha, lugar, ciudad y enlace salen exactos, sin
/// IA. Su robots.txt permite estas páginas; se lee una vez por búsqueda.
class TuBoleta {
  TuBoleta._();

  static const String base = 'https://www.tuboleta.com';
  static const Map<String, bool> _pages = {
    '/es/categorias/conciertos': false,
    '/es/categorias/festivales': true,
  };

  /// Resumen de la última lectura (para el registro de conciertos).
  static String lastInfo = '';

  static Future<List<Concert>> fetch() async {
    final out = <Concert>[];
    final notes = <String>[];
    for (final e in _pages.entries) {
      try {
        final r = await http.get(Uri.parse('$base${e.key}'), headers: const {
          'User-Agent': 'Mozilla/5.0 (Linux; Android) RockPlayIA',
          'Accept-Language': 'es-CO,es',
        }).timeout(const Duration(seconds: 20));
        if (r.statusCode != 200) {
          notes.add('${e.key}: HTTP ${r.statusCode}');
          continue;
        }
        final found = parse(utf8.decode(r.bodyBytes, allowMalformed: true),
            festival: e.value);
        notes.add('${e.key.split('/').last}: ${found.length}');
        out.addAll(found);
      } catch (err) {
        notes.add('${e.key.split('/').last}: $err');
        AppLog.w('tuboleta', err);
      }
    }
    lastInfo = 'TuBoleta: ${notes.join(', ')}';
    // Página leída pero sin tarjetas: probablemente cambió su diseño.
    if (out.isEmpty) AppLog.w('tuboleta', 'Sin eventos ($lastInfo)');
    return out;
  }

  static const Map<String, int> _months = {
    'ene': 1, 'feb': 2, 'mar': 3, 'abr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'ago': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dic': 12,
  };

  static final RegExp _card = RegExp(r'<article\b[^>]*>(.*?)</article>', dotAll: true);
  static final RegExp _href = RegExp(r'href="(/es/eventos/[^"#?]+)"');
  static final RegExp _span = RegExp(r'<span[^>]*>(.*?)</span>', dotAll: true);
  static final RegExp _date = RegExp(
      r'd-md-none[^>]*>\s*(\d{1,2})\s+([A-Za-zÁÉÍÓÚáéíóú]{3})', caseSensitive: false);

  /// Tarjetas de la cartelera → conciertos. La página no dice el año: se
  /// toma la próxima vez que llega esa fecha.
  @visibleForTesting
  static List<Concert> parse(String html, {bool festival = false, DateTime? today}) {
    final t = today ?? ConcertService._today();
    final out = <Concert>[];
    for (final m in _card.allMatches(html)) {
      final c = m.group(1)!;
      final link = _href.firstMatch(c)?.group(1);
      if (link == null) continue;
      final info = c.indexOf('content-info');
      final dates = c.indexOf('dates-container');
      if (info < 0) continue;
      final texts = [
        for (final s in _span.allMatches(c.substring(info, dates > info ? dates : c.length)))
          _text(s.group(1)!)
      ].where((s) => s.isNotEmpty).toList();
      if (texts.isEmpty) continue;
      final city = texts.length > 2 ? _nice(texts[2]) : '';
      final venue = texts.length > 1 ? _nice(texts[1]) : '';
      final band = _band(texts[0], city);
      if (band.isEmpty) continue;
      final days = <DateTime>[];
      for (final d in _date.allMatches(dates > 0 ? c.substring(dates) : c)) {
        final day = int.parse(d.group(1)!);
        final mon = _months[_plain(d.group(2)!.toLowerCase())];
        if (mon == null || day < 1 || day > 31) continue;
        var dt = DateTime(t.year, mon, day);
        if (dt.isBefore(t)) dt = DateTime(t.year + 1, mon, day);
        if (!days.contains(dt)) days.add(dt);
      }
      final isFest = festival || RegExp(r'festival|fest\b', caseSensitive: false).hasMatch(texts[0]);
      final url = '$base$link';
      // Un festival de varios días va una vez; un artista con dos fechas, dos.
      final List<DateTime?> use = days.isEmpty
          ? [null]
          : (isFest ? [days.first] : days.take(3).toList());
      for (final d in use) {
        out.add(Concert(
          band: band,
          city: city,
          venue: venue,
          date: d,
          when: d == null ? 'Por confirmar' : '',
          tickets: url,
          source: url,
          kind: isFest ? 'festival' : 'escenario',
        ));
      }
    }
    return out;
  }

  static String _text(String s) => s
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&#039;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _plain(String s) =>
      s.replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
          .replaceAll('ó', 'o').replaceAll('ú', 'u');

  /// «MELENDI | POP ROCK TOUR - MEDELLÍN» → «Melendi».
  static String _band(String title, String city) {
    var b = title.split(' | ').first.trim();
    // «… - MEDELLÍN» al final: la ciudad ya va aparte.
    final dash = b.lastIndexOf(' - ');
    if (dash > 0 && city.isNotEmpty &&
        ConcertService._fuzzy(b.substring(dash + 3)) == ConcertService._fuzzy(city)) {
      b = b.substring(0, dash).trim();
    }
    return _nice(b);
  }

  /// Todo en mayúsculas → «Título Normal» (respeta siglas como OFB o AC/DC).
  static String _nice(String s) {
    if (s != s.toUpperCase() || !RegExp(r'[A-ZÁÉÍÓÚÑ]{2}').hasMatch(s)) return s;
    // Palabras cortas comunes: en minúscula (salvo al inicio).
    const small = {
      'de', 'del', 'la', 'las', 'el', 'los', 'y', 'en', 'a', 'al', 'es', 'un',
      'una', 'con', 'por', 'sin', 'mi', 'tu', 'su', 'que', 'vs', 'by', 'the',
      'of', 'and', 'o', 'e', 'lo', 'le', 'se', 'no', 'mas', 'más', 'yo',
    };
    var i = 0;
    return s.split(' ').map((w) {
      final first = i++ == 0;
      if (w.isEmpty) return w;
      if (RegExp(r'[0-9/&]').hasMatch(w)) return w;
      final l = w.toLowerCase();
      if (small.contains(l)) return first ? l[0].toUpperCase() + l.substring(1) : l;
      // Siglas cortas (OFB, DJ, ZZ): como vienen.
      if (w.length <= 3) return w;
      return l[0].toUpperCase() + l.substring(1);
    }).join(' ');
  }
}

extension _TuBoletaGenre on ConcertService {
  static const String _genreCacheKey = 'tuboleta_genres_v1';

  /// En Rock solo quedan los eventos de rock. Se le pregunta a la IA una
  /// vez por nombre (se recuerda); sin IA, por palabras clave.
  Future<List<Concert>> _keepGenre(List<Concert> all) async {
    if (all.isEmpty || MusicModeService.general) return all;
    final sp = await Prefs.get();
    Map<String, dynamic> known = {};
    try {
      known = jsonDecode(sp.getString(_genreCacheKey) ?? '{}') as Map<String, dynamic>;
    } catch (err) { AppLog.w('tuboleta', err); }
    final names = {for (final c in all) c.band};
    final unknown = [for (final n in names) if (!known.containsKey(n)) n];
    if (unknown.isNotEmpty) {
      final got = await _classify(unknown);
      if (got != null) {
        known.addAll(got);
        // Solo los nombres que siguen en cartelera (no crece sin fin).
        known.removeWhere((k, _) => !names.contains(k));
        await sp.setString(_genreCacheKey, jsonEncode(known));
      }
    }
    final out = <Concert>[];
    for (final c in all) {
      final g = known.containsKey(c.band)
          ? '${known[c.band]}'
          : (_rockWords.hasMatch(c.band) ? 'rock' : '');
      if (g.isEmpty) continue;
      out.add(Concert(
        band: c.band, city: c.city, venue: c.venue, date: c.date,
        when: c.when, time: c.time, tickets: c.tickets, source: c.source,
        genre: g, kind: c.kind,
      ));
    }
    return out;
  }

  static final RegExp _rockWords = RegExp(
      r'\b(rock|metal|punk|grunge|hardcore|ska|indie|tributo)\b',
      caseSensitive: false);

  /// Nombre → género de rock, o '' si no es rock. null si la IA no respondió.
  Future<Map<String, String>?> _classify(List<String> names) async {
    final s = AiSettings.instance;
    await s.load();
    final list = [for (var i = 0; i < names.length; i++) '${i + 1}. ${names[i]}'].join('\n');
    final prompt = 'Estos son artistas y eventos de una boletería de Colombia. '
        'Di cuáles son ${ConcertService._scope}. Si no estás seguro de que un '
        'artista sea de rock, no lo incluyas. Responde SOLO con JSON: '
        '{"rock":[{"n":1,"genero":"${ConcertService._genreList}"}]} '
        '(n es el número de la lista).\n\n$list';
    String? raw;
    final gKey = s.geminiKey.trim();
    if (gKey.isNotEmpty) {
      try {
        raw = await _gemini('gemini-flash-lite-latest', gKey, prompt, search: false);
      } catch (err) { AppLog.w('tuboleta', err); }
    }
    final qKey = s.groqKey.trim();
    if (raw == null && qKey.isNotEmpty) {
      try {
        raw = await _groq(s.groqModel, qKey, prompt, json: true);
      } catch (err) { AppLog.w('tuboleta', err); }
    }
    if (raw == null) return null;
    try {
      final a = raw.indexOf('{'), b = raw.lastIndexOf('}');
      final j = jsonDecode(raw.substring(a, b + 1)) as Map;
      final out = {for (final n in names) n: ''};
      for (final e in (j['rock'] as List? ?? const [])) {
        if (e is! Map) continue;
        final n = int.tryParse('${e['n']}') ?? 0;
        if (n < 1 || n > names.length) continue;
        final g = '${e['genero'] ?? ''}'.trim();
        out[names[n - 1]] = g.isEmpty || g.contains('|') ? 'rock' : g;
      }
      return out;
    } catch (err) {
      AppLog.w('tuboleta', err);
      return null;
    }
  }
}
