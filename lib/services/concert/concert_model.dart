part of '../concert_service.dart';

// Separado de concert_service.dart solo para ordenar: mismo código.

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
