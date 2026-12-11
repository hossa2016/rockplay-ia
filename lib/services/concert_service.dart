import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'ai_client.dart';
import 'ai_settings.dart';
import 'music_mode.dart';
import 'prefs.dart';
import 'app_log.dart';
import 'data_saver.dart';
import 'text_norm.dart';

part 'concert/concert_search.dart';
part 'concert/concert_tuboleta.dart';

/// Un concierto encontrado en internet.
class Concert {
  final String band;
  final String city;
  final String venue;
  /// Nula cuando el concierto está anunciado sin fecha exacta.
  final DateTime? date;
  /// Lo que se sabe de la fecha si no es exacta ("Marzo 2027").
  final String when;
  final String time;
  final String tickets;
  final String source;
  /// Género principal (punk, grunge, metal…).
  final String genre;
  /// "bar", "escenario" o "festival".
  final String kind;
  /// Búsquedas seguidas en las que ya no apareció (a la 2.ª se descarta).
  final int misses;

  /// El bar publicó la fecha pero no quién toca: la «banda» es el lugar
  /// («La Cúpula» en La Cúpula Rock Bar).
  bool get lineupUnknown {
    final b = ConcertService._fuzzy(band), v = ConcertService._fuzzy(venue);
    if (b.isEmpty) return true;
    if (v.isEmpty) return false;
    return v.contains(b) || b.contains(v);
  }

  /// Nombre para mostrar.
  String get title => lineupUnknown
      ? 'Toques en ${venue.isNotEmpty ? venue : band}'
      : band;

  const Concert({
    required this.band,
    required this.city,
    required this.venue,
    required this.date,
    this.when = '',
    this.time = '',
    this.tickets = '',
    this.source = '',
    this.genre = '',
    this.kind = '',
    this.misses = 0,
  });

  Concert missedOnce() => Concert(
        band: band,
        city: city,
        venue: venue,
        date: date,
        when: when,
        time: time,
        tickets: tickets,
        source: source,
        genre: genre,
        kind: kind,
        misses: misses + 1,
      );

  Map<String, dynamic> toJson() => {
        'banda': band,
        'ciudad': city,
        'lugar': venue,
        'fecha': date == null ? '' : _ymd(date!),
        'cuando': when,
        'hora': time,
        'boletas': tickets,
        'fuente': source,
        'genero': genre,
        'tipo': kind,
        if (misses > 0) 'faltas': misses,
      };

  /// «Teatro universidad de medellín» → «Teatro Universidad de Medellín».
  /// Respeta lo que ya trae mayúsculas internas (siglas, «BarCo»).
  static String _cap(String s) {
    const small = {'de', 'del', 'la', 'las', 'el', 'los', 'y', 'en', 'a'};
    var i = 0;
    return s.split(' ').map((w) {
      final first = i++ == 0;
      if (w.isEmpty) return w;
      if (w != w.toLowerCase()) return w;
      if (!first && small.contains(w)) return w;
      return w[0].toUpperCase() + w.substring(1);
    }).join(' ');
  }

  static Concert? fromJson(dynamic j) {
    if (j is! Map) return null;
    String s(String k) => (j[k] ?? '').toString().trim();
    // Sin banda pero con lugar = toque sin cartel («Toques en…»).
    final band = s('banda').isEmpty ? s('lugar') : s('banda');
    final date = DateTime.tryParse(s('fecha'));
    if (band.isEmpty) return null;
    return Concert(
      band: band,
      city: s('ciudad'),
      venue: _cap(s('lugar')),
      date: date == null ? null : DateTime(date.year, date.month, date.day),
      when: date == null ? (s('cuando').isEmpty ? 'Por confirmar' : s('cuando')) : '',
      time: s('hora'),
      // Solo boleterías conocidas y por https: la IA arma estos enlaces
      // desde webs e Instagram, y un botón «Boletas» lleva a pagar.
      tickets: safeTicket(s('boletas')).isNotEmpty
          ? safeTicket(s('boletas'))
          : safeTicket(s('fuente')),
      source: _url(s('fuente')),
      genre: s('genero'),
      kind: s('tipo').toLowerCase(),
      misses: int.tryParse(s('faltas')) ?? 0,
    );
  }

  /// Boleterías conocidas: si la fuente es una de ellas, es el enlace de compra.
  static const List<String> ticketSites = [
    'tuboleta.com',
    'eticket.co',
    'ticketmaster.co',
    'ticketmaster.com',
    'taquillalive.com',
    'primerafila.com.co',
    'colboletos.com',
    'passline.com',
    'livepass.com',
    'ticketshop.com.co',
  ];

  /// [url] si es https y de una boletería conocida; si no, ''.
  static String safeTicket(String url) {
    final u = Uri.tryParse(url.trim());
    if (u == null || u.scheme != 'https') return '';
    return isTicketSite(url.trim()) ? url.trim() : '';
  }

  static bool isTicketSite(String url) {
    final h = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return h.isNotEmpty && ticketSites.any((t) => h == t || h.endsWith('.$t'));
  }

  /// Búsqueda en Google de boletas para cuando no hay enlace directo.
  String get ticketSearchUrl => Uri.https('www.google.com', '/search', {
        'q': '$band ${city.isEmpty ? 'Colombia' : city} boletas',
      }).toString();

  static String _url(String u) =>
      u.startsWith('http://') || u.startsWith('https://') ? u : '';
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Escenarios conocidos y su ciudad real (la búsqueda a veces pone «Cota»
/// o «Chía» para un concierto en Bogotá).
const Map<String, String> _venueCity = {
  'vive claro': 'Bogotá',
  'movistar arena': 'Bogotá',
  'coliseo medplus': 'Bogotá',
  'coliseo live': 'Bogotá',
  'estadio el campín': 'Bogotá',
  'estadio el campin': 'Bogotá',
  'parque simón bolívar': 'Bogotá',
  'parque simon bolivar': 'Bogotá',
  'royal center': 'Bogotá',
  'teatro colsubsidio': 'Bogotá',
  'teatro jorge eliécer gaitán': 'Bogotá',
  'teatro jorge eliecer gaitan': 'Bogotá',
  'ágora bogotá': 'Bogotá',
  'agora bogota': 'Bogotá',
  'estadio atanasio girardot': 'Medellín',
  'la macarena': 'Medellín',
  'teatro metropolitano': 'Medellín',
  'arena cañaveralejo': 'Cali',
  'arena canaveralejo': 'Cali',
  'estadio pascual guerrero': 'Cali',
};

/// ¿Es un tributo y no la banda real? («Tributo a Soda Stereo», «… Tribute»).
bool isTribute(Concert c) => RegExp(
        r'\btribut[oe]s?\b|\btribute\b|\bhomenaje\b|\bcover band\b',
        caseSensitive: false)
    .hasMatch('${c.band} ${c.venue}');

/// Ciudad del concierto, corregida por el escenario cuando se conoce.
/// Cruza un concierto con tus bandas (lógica pura, sin datos guardados).
abstract final class BandMatch {
  /// Minúsculas, sin tildes (conserva la ñ), sin «The» ni signos.
  static String fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áà]'), 'a')
      .replaceAll(RegExp('[éè]'), 'e')
      .replaceAll(RegExp('[íì]'), 'i')
      .replaceAll(RegExp('[óò]'), 'o')
      .replaceAll(RegExp('[úù]'), 'u')
      .replaceAll(RegExp(r'^the\s+'), '')
      .replaceAll(RegExp(r'[^a-z0-9ñ ]'), '')
      .trim();

  /// Nombres demasiado genéricos para cruzarlos con un cartel.
  static const Set<String> _generic = {
    'rock', 'love', 'metal', 'punk', 'live', 'band', 'banda', 'grupo',
    'various artists', 'varios artistas', 'música', 'musica', 'tributo',
  };

  /// La banda de [c] (o del cartel del festival) que es tuya, si hay.
  /// Los tributos («Tributo a…», «Tribute») no cuentan como la banda real.
  static String? of(Concert c, List<String> bands) {
    final full = fold(c.band);
    if (RegExp(r'\btribut').hasMatch(full)) return null;
    final t = ' $full ';
    for (final b in bands) {
      final k = fold(b);
      if (k.length < 4 && !RegExp(r'\d').hasMatch(k)) continue;
      if (_generic.contains(k)) continue;
      if (t.contains(' $k ')) return b;
    }
    return null;
  }
}

String concertCity(Concert c) {
  final v = c.venue.toLowerCase();
  for (final e in _venueCity.entries) {
    if (v.contains(e.key)) return e.value;
  }
  return c.city.trim();
}

const List<String> kMonthsShort = [
  'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
  'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
];
const List<String> kMonthsLong = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

class ConcertState {
  final List<Concert> items;
  final DateTime? updatedAt;
  final bool loading;
  final String? error;
  final bool noKey;

  const ConcertState({
    this.items = const [],
    this.updatedAt,
    this.loading = false,
    this.error,
    this.noKey = false,
  });
}

/// Busca en internet (Gemini + Google) los conciertos de rock en Colombia
/// de los próximos 12 meses. Guarda el resultado y solo vuelve a buscar
/// cada 3 días o cuando el usuario lo pide.
class ConcertService {
  ConcertService._();
  static final ConcertService instance = ConcertService._();

  /// Lo que se necesita del radar (tus bandas y el aviso de conciertos
  /// nuevos). Lo conecta main.dart: el radar ya lee los conciertos, y si
  /// los conciertos importaran el radar se armaría un ciclo.
  static Future<List<String>> Function() radarBands = () async => const [];
  static Future<void> Function() onNewConcerts = () async {};

  /// Cada 3 días; cada 7 si las claves de búsqueda llegaron de un amigo
  /// (20 teléfonos con la misma clave agotaban el plan gratis).
  static Duration get refreshEvery =>
      _sharedKeys ? const Duration(days: 7) : const Duration(days: 3);
  static bool _sharedKeys = false;
  static const String _sharedPref = 'concert_shared_keys_v1';

  static Future<void> markSharedSearchKeys() async {
    _sharedKeys = true;
    try {
      final sp = await Prefs.get();
      await sp.setBool(_sharedPref, true);
    } catch (e) { AppLog.w('concert_service', e); }
  }
  static String get _cacheKey => MusicModeService.general
      ? 'concerts_cache_general_v1'
      : 'concerts_cache_v1';

  /// Géneros de la búsqueda según el modo.
  static String get _scope => GenreProfile.current.concertScope;

  static String get _genreList => GenreProfile.current.concertGenres;

  /// Al cambiar de modo: cada modo tiene su propia lista guardada.
  void resetForMode() {
    _cacheRead = false;
    // Los bares de rock son solo del modo rock; en el general, los tuyos.
    bars = MusicModeService.general ? <String>[] : List<String>.of(defaultBars);
    state.value = const ConcertState();
  }

  /// Bares de rock que el usuario sigue; se buscan uno por uno.
  static const List<String> defaultBars = [
    'Barnaby Jones',
    'Kings Rock',
    'La Cúpula',
    'Virus Pub',
    'Jungle Burger',
  ];
  static String get _barsKey =>
      MusicModeService.general ? 'concert_bars_general_v1' : 'concert_bars_v1';
  List<String> bars = MusicModeService.general
      ? <String>[]
      : List<String>.of(defaultBars);

  Future<void> saveBars(List<String> list) async {
    bars = list.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    try {
      final sp = await Prefs.get();
      await sp.setStringList(_barsKey, bars);
    } catch (e) { AppLog.w('concert_service', e); }
  }

  /// Cada línea es "Nombre del bar @usuario" (el @usuario es opcional).
  /// Acepta "Nombre @usuario", "Nombre instagram.com/usuario" o el enlace
  /// que da Instagram al tocar «Copiar enlace del perfil».
  static final RegExp _igLink =
      RegExp(r'(?:https?://)?(?:www\.)?instagram\.com/([A-Za-z0-9._]+)[^\s]*');

  static String barName(String line) {
    var t = line.replaceAll(_igLink, '');
    final i = t.indexOf('@');
    if (i >= 0) t = t.substring(0, i);
    return t.trim();
  }

  static String? barHandle(String line) {
    final l = _igLink.firstMatch(line);
    if (l != null) return l.group(1);
    final m = RegExp(r'@([A-Za-z0-9._]+)').firstMatch(line);
    return m?.group(1);
  }

  List<String> get barNames =>
      bars.map(barName).where((e) => e.isNotEmpty).toList();

  /// ¿El lugar del concierto es uno de los bares guardados?
  bool isFavoriteBar(Concert c) {
    final v = '${c.venue} ${c.band}'.toLowerCase();
    return barNames.any((b) => v.contains(b.toLowerCase()));
  }

  static final RegExp _barWords = RegExp(
      r'\b(bar|pub|taberna|bodega|club|caf[eé]|cantina|pascasia)\b',
      caseSensitive: false);

  /// Toques en bares: tus bares o cualquier bar, pub o club.
  bool isBar(Concert c) =>
      c.kind == 'bar' || isFavoriteBar(c) || _barWords.hasMatch(c.venue);

  final ValueNotifier<ConcertState> state =
      ValueNotifier<ConcertState>(const ConcertState());
  bool _cacheRead = false;
  bool _radarDone = false;

  /// Solo la caché (sin buscar de nuevo ni gastar IA).
  Future<void> loadCache() async {
    if (_cacheRead) return;
    _cacheRead = true;
    await _readCache();
  }

  /// Lee la caché y busca de nuevo si está vieja.
  Future<void> ensureLoaded() async {
    await loadCache();
    if (!_radarDone) {
      _radarDone = true;
      // Radar: revisa al abrir la app (una vez al día) si hay conciertos
      // de tus bandas que aún no te avisé.
      unawaited(onNewConcerts());
    }
    final s = state.value;
    if (s.loading) return;
    try {
      _sharedKeys = (await Prefs.get()).getBool(_sharedPref) ?? false;
    } catch (err) { AppLog.w('concert_service', err); }
    final old = s.updatedAt == null ||
        DateTime.now().difference(s.updatedAt!) > refreshEvery;
    // Automático solo con WiFi (con Apify baja y sube varios MB). Tirar
    // para actualizar sigue funcionando con datos. La primera vez, siempre.
    if (old && (s.updatedAt == null || await DataSaver.instance.onWifi())) {
      await refresh();
    }
  }

  Future<void> refresh() async {
    if (state.value.loading) return;
    final prev = state.value;
    state.value = ConcertState(
        items: prev.items, updatedAt: prev.updatedAt, loading: true);
    final gen = MusicModeService.generation;
    // TuBoleta se lee en paralelo con la búsqueda: fechas y lugares exactos
    // sin gastar IA (y funciona aunque no haya claves).
    final tbF = TuBoleta.fetch().catchError((Object e) => <Concert>[]);
    await AiSettings.instance.load();
    final noKey = AiSettings.instance.geminiKey.trim().isEmpty &&
        AiSettings.instance.groqKey.trim().isEmpty;
    try {
      var ai = const <Concert>[];
      Object? aiErr;
      if (!noKey) {
        try {
          ai = await _search();
        } catch (e) {
          aiErr = e;
        }
      }
      final tb = await _keepGenre(_upcoming(await tbF));
      // Cambió el modo mientras buscaba: este resultado es del otro modo.
      if (gen != MusicModeService.generation) return;
      lastLog.value = [
        TuBoleta.lastInfo,
        if (tb.isNotEmpty) 'TuBoleta ($_modeName): ${tb.length}',
        if (!noKey && lastLog.value.isNotEmpty) lastLog.value,
      ].join('\n');
      // TuBoleta primero: si el mismo concierto sale dos veces, queda el
      // de la boletería (fecha y enlace exactos).
      final found = _upcoming([...tb, ...ai]);
      if (found.isEmpty && aiErr != null) throw aiErr;
      // Búsqueda vacía (probablemente falló a medias): no cuenta como
      // «ya no aparece» para lo que estaba.
      final list =
          found.isEmpty ? _upcoming(prev.items) : _merge(found, prev.items);
      final now = DateTime.now();
      state.value = ConcertState(items: list, updatedAt: now, noKey: noKey);
      unawaited(_writeCache(list, now));
      // Radar: avisa si apareció un concierto de tus bandas.
      unawaited(onNewConcerts());
    } catch (e) {
      if (gen != MusicModeService.generation) return;
      state.value = ConcertState(
        items: _upcoming(prev.items),
        updatedAt: prev.updatedAt,
        error: e is String ? e : 'No se pudo buscar conciertos.',
        noKey: noKey,
      );
    }
  }

  static String get _modeName => MusicModeService.general ? 'todos los géneros' : 'rock';

  Future<void> _readCache() async {
    try {
      final sp = await Prefs.get();
      final saved = sp.getStringList(_barsKey);
      if (saved != null) bars = saved;
      final raw = sp.getString(_cacheKey);
      if (raw == null) return;
      final j = jsonDecode(raw);
      final at = DateTime.tryParse((j['at'] ?? '').toString());
      final items = <Concert>[
        for (final e in (j['items'] as List? ?? const []))
          if (Concert.fromJson(e) != null) Concert.fromJson(e)!,
      ];
      state.value = ConcertState(items: _upcoming(items), updatedAt: at);
    } catch (e) { AppLog.w('concert_service', e); }
  }

  Future<void> _writeCache(List<Concert> list, DateTime at) async {
    try {
      final sp = await Prefs.get();
      await sp.setString(
          _cacheKey,
          jsonEncode({
            'at': at.toIso8601String(),
            'items': [for (final c in list) c.toJson()],
          }));
    } catch (e) { AppLog.w('concert_service', e); }
  }

  /// Une lo nuevo con lo que ya se había encontrado: una búsqueda nueva
  /// puede dejar por fuera un concierto que sigue vigente (p. ej. Slipknot).
  /// Los viejos se quedan hasta que pase su fecha, salvo que falten en dos
  /// búsquedas seguidas (uno inventado una vez ya no queda para siempre) o
  /// que la misma banda en el mismo lugar aparezca con otra fecha
  /// (cambio de fecha: antes salía dos veces).
  static List<Concert> mergeResults(List<Concert> fresh, List<Concert> old) =>
      _merge(fresh, old);

  static List<Concert> _merge(List<Concert> fresh, List<Concert> old) {
    String b(Concert c) => c.band.toLowerCase().split('(').first.trim();
    String key(Concert c) => c.date == null ? b(c) : '${b(c)}|${_ymd(c.date!)}';
    final have = {for (final c in fresh) key(c)};
    final bands = {for (final c in fresh) b(c)};
    final placed = {
      for (final c in fresh)
        if (c.date != null && c.venue.isNotEmpty) '${b(c)}@${_fuzzy(c.venue)}'
    };
    return _upcoming([
      ...fresh,
      for (final c in old)
        if (!have.contains(key(c)) &&
            c.misses < 1 &&
            // Si ahora tiene fecha exacta, descarta el viejo "por confirmar".
            !(c.date == null && bands.contains(b(c))) &&
            !(c.date != null &&
                c.venue.isNotEmpty &&
                placed.contains('${b(c)}@${_fuzzy(c.venue)}')))
          c.missedOnce(),
    ]);
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static String _fuzzy(String s) {
    // Sin tildes ni signos (TextNorm.fold) y sin letras repetidas seguidas.
    final b = StringBuffer();
    var prev = -1;
    for (final c in TextNorm.fold(s).codeUnits) {
      if (c == prev) continue;
      b.writeCharCode(c);
      prev = c;
    }
    final r = b.toString();
    return r.startsWith('the') && r.length > 5 ? r.substring(3) : r;
  }

  static DateTime _limit() {
    final t = _today();
    return DateTime(t.year + 1, t.month, t.day);
  }

  /// Quita los que ya pasaron o están a más de 12 meses, ordena por fecha,
  /// deja al final los de fecha por confirmar y quita repetidos.
  static List<Concert> _upcoming(List<Concert> list) {
    final from = _today();
    final to = _limit();
    final seen = <String>{};
    final dated = <Concert>[];
    final tbd = <Concert>[];
    for (final c in list) {
      final d = c.date;
      if (d != null && (d.isBefore(from) || d.isAfter(to))) continue;
      // Nombre "difuso": sin tildes/símbolos y sin letras repetidas, así
      // "Kakkmaddafakk" y "Kakkmadafakk" cuentan como la misma banda.
      final k = '${_fuzzy(c.band)}|${d == null ? '' : _ymd(d)}';
      final k3 = d != null && c.city.trim().isNotEmpty
          ? '${_fuzzy(c.band)}|${_fuzzy(c.city)}|${_ymd(d)}'
          : null;
      // Mismo lugar y misma fecha = mismo evento aunque lo nombren distinto.
      final v = c.venue.toLowerCase().trim();
      final k2 = d != null && v.length > 3 && v != 'tba' ? '$v|${_ymd(d)}' : null;
      if (!seen.add(k)) continue;
      if (k2 != null && !seen.add(k2)) continue;
      if (k3 != null && !seen.add(k3)) continue;
      (d == null ? tbd : dated).add(c);
    }
    dated.sort((a, b) => a.date!.compareTo(b.date!));
    return [...dated, ...tbd];
  }

  Future<List<Concert>> _search() async {
    final s = AiSettings.instance;
    final from = _ymd(_today());
    final to = _ymd(_limit());
    final prompt =
        'Hoy es $from. Busca en internet los conciertos y festivales '
        '${GenreProfile.current.ofMusic} '
        'que se van a presentar en Colombia entre $from y $to (los próximos '
        '12 meses). Incluye todos los géneros $_scope; '
        'artistas internacionales y '
        'colombianas; en cualquier ciudad del país. Revisa varias fuentes '
        '(boleterías como Tuboleta, eTicket, Ticketmaster y Taquilla Live, '
        'medios de música y redes oficiales de los festivales). Incluye solo '
        'eventos anunciados oficialmente, con fecha dentro de ese rango. No '
        'inventes nada: si no conoces un dato, déjalo vacío. Para un festival '
        'usa como "banda" el nombre del festival seguido de las bandas '
        'principales entre paréntesis. Si un concierto ya está anunciado '
        'pero aún no tiene fecha exacta, inclúyelo igual: deja "fecha" vacía '
        'y pon en "cuando" lo que se sepa (por ejemplo "Marzo 2027" o '
        '"Por confirmar"). Incluye también los que aún no tienen boletería '
        'abierta.\n'
        'Responde SOLO con JSON válido, sin texto adicional, con esta forma:\n'
        '{"conciertos":[{"banda":"","ciudad":"","lugar":"","fecha":"AAAA-MM-DD o vacío","cuando":"",'
        '"hora":"","boletas":"url de compra o vacío","fuente":"url donde se '
        'anunció","genero":"$_genreList","tipo":"bar|escenario|festival"}]}';

    final errors = <String>[];
    // 1) Tavily busca en la web y Gemini/Groq (sin búsqueda) ordenan.
    if (s.tavilyKey.trim().isNotEmpty) {
      try {
        return await _viaTavily(s.tavilyKey.trim(), from, to);
      } catch (e) {
        errors.add('Tavily: $e');
      }
    }
    final geminiKey = s.geminiKey.trim();
    if (geminiKey.isNotEmpty) {
      for (final model in <String>{s.geminiModel, 'gemini-2.5-flash'}) {
        try {
          return _parse(await _gemini(model, geminiKey, prompt));
        } catch (e) {
          errors.add('Gemini ($model): $e');
        }
      }
    }
    final groqKey = s.groqKey.trim();
    if (groqKey.isNotEmpty) {
      for (final model in const ['groq/compound', 'groq/compound-mini']) {
        try {
          return _parse(await _groq(model, groqKey, prompt));
        } catch (e) {
          errors.add('Groq ($model): $e');
        }
      }
    }
    debugPrint('Conciertos: ${errors.join(' | ')}');
    if (errors.isEmpty) throw 'Falta una clave de Gemini o Groq.';
    // Muestra el error de la opción principal (Tavily si hay clave).
    throw 'No se pudo buscar en internet (${errors.first}). Intenta más tarde.';
  }

  /// Detalle de la última búsqueda (para revisar qué encontró cada grupo).
  final ValueNotifier<String> lastLog = ValueNotifier<String>('');


  /// Eventos leídos en la última respuesta, antes de quitar los vencidos.
  static int _lastRaw = 0;
  String _igStats = '';

  static List<Concert> _parse(String text) {
    final t = text.trim();
    final obj = t.indexOf('{');
    final arr = t.indexOf('[');
    final useArr = arr >= 0 && (obj < 0 || arr < obj);
    final start = useArr ? arr : obj;
    final end = useArr ? t.lastIndexOf(']') : t.lastIndexOf('}');
    if (start < 0 || end <= start) {
      final peek = t.length > 60 ? '${t.substring(0, 60)}…' : t;
      throw 'respuesta sin datos: "$peek"';
    }
    try {
      final j = jsonDecode(t.substring(start, end + 1));
      List raw = const [];
      if (j is List) {
        raw = j;
      } else if (j is Map) {
        final v = j['conciertos'] ?? j['concerts'] ??
            j.values.firstWhere((e) => e is List, orElse: () => null);
        if (v is List) raw = v;
      }
      final all = <Concert>[
        for (final e in raw)
          if (Concert.fromJson(e) != null) Concert.fromJson(e)!,
      ];
      _lastRaw = all.length;
      return _upcoming(all);
    } catch (err) {
      AppLog.w('concert_service', err);
      throw 'respuesta incompleta';
    }
  }
}

/// "hace 2 días", "justo ahora"…
String concertsUpdatedLabel(DateTime? at) {
  if (at == null) return 'Aún no se ha buscado';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 2) return 'Actualizado justo ahora';
  if (d.inHours < 1) return 'Actualizado hace ${d.inMinutes} min';
  if (d.inDays < 1) {
    return 'Actualizado hace ${d.inHours} ${d.inHours == 1 ? 'hora' : 'horas'}';
  }
  return 'Actualizado hace ${d.inDays} ${d.inDays == 1 ? 'día' : 'días'}';
}
