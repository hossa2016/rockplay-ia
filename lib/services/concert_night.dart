import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_settings.dart';
import 'prefs.dart';
import 'setlist_service.dart';
import 'stats_service.dart';
import 'app_log.dart';

/// Lo que el usuario apostó antes del concierto (la quiniela del setlist).
class SetlistBet {
  final String opener;
  final String closer;
  final List<String> picks;
  final int at; // cuándo la hizo (ms)
  const SetlistBet(this.opener, this.closer, this.picks, this.at);

  Map<String, dynamic> toJson() =>
      {'o': opener, 'c': closer, 'p': picks, 'at': at};
  static String _cut(Object? v) {
    final s = '${v ?? ''}'.trim();
    return s.length > 80 ? s.substring(0, 80) : s;
  }

  /// Sin repetidas y con tope (un código de amigo no puede inflar puntos).
  static SetlistBet fromJson(Map j) {
    final seen = <String>{};
    final picks = <String>[];
    for (final p in (j['p'] is List ? j['p'] as List : const [])) {
      final s = _cut(p);
      if (s.isNotEmpty && seen.add(s.toLowerCase())) picks.add(s);
      if (picks.length >= maxPicks) break;
    }
    return SetlistBet(_cut(j['o']), _cut(j['c']), picks,
        (j['at'] as num?)?.toInt() ?? 0);
  }

  static const int maxPicks = 5;
}

/// Resultado de comparar la quiniela con el setlist real.
class BetScore {
  final int points;
  final bool opener;
  final bool closer;
  final int hits; // canciones elegidas que sí sonaron
  final List<String> actual; // setlist real, en orden
  const BetScore(this.points, this.opener, this.closer, this.hits, this.actual);
}

/// Un sello del pasaporte de conciertos.
class Stamp {
  final String band;
  final String venue;
  final String city;
  final String date; // yyyy-MM-dd
  final int songs; // canciones que sonaron (0 si no se supo)
  final int points; // puntos de la quiniela (-1 si no hubo)
  const Stamp(this.band, this.venue, this.city, this.date, this.songs,
      this.points);

  Map<String, dynamic> toJson() => {
        'b': band, 'v': venue, 'c': city, 'd': date, 's': songs, 'p': points
      };
  static Stamp fromJson(Map j) => Stamp('${j['b'] ?? ''}', '${j['v'] ?? ''}',
      '${j['c'] ?? ''}', '${j['d'] ?? ''}', (j['s'] as num?)?.toInt() ?? 0,
      (j['p'] as num?)?.toInt() ?? -1);
}

/// «Noche de concierto completa»: antes (avance de canciones dominadas y
/// quiniela), el día (camino al toque) y después (setlist real, puntaje y
/// sello en el pasaporte).
///
/// Puntaje de la quiniela: acertar la primera canción 3, la última 3 y cada
/// elegida que sonó 1.
class ConcertNight {
  ConcertNight._();

  static String _k(String band) => band.trim().toLowerCase();
  static String day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ---- Canciones dominadas ----

  /// Marcadas a mano como «me la sé».
  static Future<Set<String>> marked(String band) async {
    final sp = await Prefs.get();
    return (sp.getStringList('cn_known_${_k(band)}') ?? const []).toSet();
  }

  static Future<void> setMarked(String band, String title, bool v) async {
    final sp = await Prefs.get();
    final s = await marked(band);
    v ? s.add(title.toLowerCase()) : s.remove(title.toLowerCase());
    await sp.setStringList('cn_known_${_k(band)}', s.toList());
  }

  /// Dominadas: marcadas a mano o escuchadas 2 veces o más en 60 días.
  static Future<Set<String>> mastered(
      String band, List<SetlistSong> setlist) async {
    final out = await marked(band);
    try {
      final plays = await StatsService.instance.plays(days: 60);
      final count = <String, int>{};
      final b = _k(band);
      for (final p in plays) {
        if (!p.artist.toLowerCase().contains(b)) continue;
        final t = p.title.toLowerCase();
        for (final s in setlist) {
          final st = s.title.toLowerCase();
          if (t.contains(st)) count[st] = (count[st] ?? 0) + 1;
        }
      }
      out.addAll(count.entries.where((e) => e.value >= 2).map((e) => e.key));
    } catch (e) { AppLog.w('concert_night', e); }
    return out;
  }

  // ---- Quiniela ----

  static String _betKey(String band, DateTime date) =>
      'cn_bet_${_k(band)}_${day(date)}';

  static Future<SetlistBet?> bet(String band, DateTime date) async {
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_betKey(band, date));
      if (raw == null) return null;
      return SetlistBet.fromJson(jsonDecode(raw) as Map);
    } catch (err) {
      AppLog.w('concert_night', err);
      return null;
    }
  }

  static Future<void> saveBet(String band, DateTime date, SetlistBet b) async {
    final sp = await Prefs.get();
    await sp.setString(_betKey(band, date), jsonEncode(b.toJson()));
  }

  // ---- Quiniela entre amigos ----

  /// Código para que un amigo cargue tu quiniela y comparen puntos.
  static String betCode(SetlistBet b, String name, {String? band, DateTime? date}) =>
      'RP1.' +
      base64Url
          .encode(utf8.encode(jsonEncode({
            'n': name,
            ...b.toJson(),
            if (band != null) 'b': band,
            if (date != null) 'd': day(date),
          })))
          .replaceAll('=', '');

  /// Banda y fecha del concierto que trae el código (si las trae).
  static (String, DateTime)? codeConcert(String code) {
    try {
      final m = RegExp(r'RP1\.([A-Za-z0-9_-]{8,5000})').firstMatch(code.trim());
      if (m == null) return null;
      var b64 = m.group(1)!;
      while (b64.length % 4 != 0) {
        b64 += '=';
      }
      final j = jsonDecode(utf8.decode(base64Url.decode(b64))) as Map;
      var band = '${j['b'] ?? ''}'.trim();
      final d = DateTime.tryParse('${j['d'] ?? ''}');
      if (band.isEmpty || d == null) return null;
      if (band.length > 60) band = band.substring(0, 60);
      return (band, d);
    } catch (err) {
      AppLog.w('concert_night', err);
      return null;
    }
  }

  /// Lee un código de amigo (null si no es válido).
  static (String, SetlistBet)? parseCode(String code) {
    try {
      if (code.length > 6000) return null;
      final m = RegExp(r'RP1\.([A-Za-z0-9_-]{8,5000})').firstMatch(code.trim());
      if (m == null) return null;
      var b64 = m.group(1)!;
      while (b64.length % 4 != 0) {
        b64 += '=';
      }
      final j = jsonDecode(utf8.decode(base64Url.decode(b64))) as Map;
      final bet = SetlistBet.fromJson(j);
      if (bet.opener.isEmpty && bet.picks.isEmpty) return null;
      var n = '${j['n'] ?? ''}'.replaceAll(RegExp(r'[\x00-\x1F<>]'), '').trim();
      if (n.length > 20) n = n.substring(0, 20);
      return (n.isEmpty ? 'Un amigo' : n, bet);
    } catch (err) {
      AppLog.w('concert_night', err);
      return null;
    }
  }

  static String _friendsKey(String band, DateTime date) =>
      'cn_friends_${_k(band)}_${day(date)}';

  static Future<List<(String, SetlistBet)>> friends(
      String band, DateTime date) async {
    try {
      final sp = await Prefs.get();
      final l = jsonDecode(sp.getString(_friendsKey(band, date)) ?? '[]') as List;
      return [
        for (final e in l)
          ('${(e as Map)['n']}', SetlistBet.fromJson(e['b'] as Map))
      ];
    } catch (err) {
      AppLog.w('concert_night', err);
      return const [];
    }
  }

  static Future<void> addFriend(
      String band, DateTime date, String name, SetlistBet b) async {
    final sp = await Prefs.get();
    final all = [
      for (final f in await friends(band, date))
        if (f.$1 != name) f,
      (name, b),
    ];
    if (all.length > 20) all.removeRange(0, all.length - 20);
    await sp.setString(_friendsKey(band, date),
        jsonEncode([for (final f in all) {'n': f.$1, 'b': f.$2.toJson()}]));
  }

  static BetScore score(SetlistBet b, List<String> actual) {
    final low = [for (final a in actual) a.toLowerCase()];
    final op = low.isNotEmpty && low.first == b.opener.toLowerCase();
    final cl = low.isNotEmpty && low.last == b.closer.toLowerCase();
    final hits = {for (final p in b.picks) p.toLowerCase()}
        .where(low.contains)
        .length;
    return BetScore((op ? 3 : 0) + (cl ? 3 : 0) + hits, op, cl, hits, actual);
  }

  /// Setlist real del concierto de esa fecha (setlist.fm). Vacío si aún no
  /// se publicó; null si no hay clave o falló la conexión.
  static Future<List<String>?> actualSetlist(String band, DateTime date,
      {String city = ''}) async {
    await AiSettings.instance.load();
    final key = AiSettings.instance.setlistKey.trim();
    if (key.isEmpty) return null;
    final d = '${date.day.toString().padLeft(2, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-${date.year}';
    try {
      final r = await http.get(
        Uri.https('api.setlist.fm', '/rest/1.0/search/setlists',
            {'artistName': band, 'date': d, 'p': '1'}),
        headers: {'x-api-key': key, 'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 12));
      if (r.statusCode == 404) return const [];
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      // Con la ciudad, primero el de esa ciudad (evita traer el setlist de
      // un tributo u otra banda con el mismo nombre en otro lugar).
      final all = [...((j['setlist'] as List?) ?? const [])];
      final c = city.trim().toLowerCase();
      if (c.isNotEmpty) {
        all.sort((a, b) {
          bool here(dynamic x) => '${(((x as Map)['venue'] as Map?)?['city'] as Map?)?['name'] ?? ''}'
              .toLowerCase()
              .contains(c);
          return (here(b) ? 1 : 0) - (here(a) ? 1 : 0);
        });
      }
      for (final sl in all) {
        final songs = <String>[];
        for (final set in ((sl['sets'] as Map?)?['set'] as List?) ?? const []) {
          for (final s in (set['song'] as List?) ?? const []) {
            final n = '${s['name'] ?? ''}'.trim();
            if (n.isNotEmpty && s['tape'] != true) songs.add(n);
          }
        }
        if (songs.isNotEmpty) return songs;
      }
      return const [];
    } catch (err) {
      AppLog.w('concert_night', err);
      return null;
    }
  }

  // ---- Pasaporte ----

  static const _passKey = 'cn_passport_v1';

  static Future<List<Stamp>> passport() async {
    try {
      final sp = await Prefs.get();
      final l = jsonDecode(sp.getString(_passKey) ?? '[]') as List;
      final out = [for (final e in l) Stamp.fromJson(e as Map)]
        ..sort((a, b) => b.date.compareTo(a.date));
      return out;
    } catch (err) {
      AppLog.w('concert_night', err);
      return const [];
    }
  }

  static Future<bool> stamped(String band, DateTime date) async {
    final d = day(date), b = _k(band);
    return (await passport()).any((s) => s.date == d && _k(s.band) == b);
  }

  static Future<void> stamp(Stamp s) async {
    final sp = await Prefs.get();
    final all = [
      for (final e in await passport())
        if (!(e.date == s.date && _k(e.band) == _k(s.band))) e,
      s,
    ];
    await sp.setString(
        _passKey, jsonEncode([for (final e in all) e.toJson()]));
  }
}
