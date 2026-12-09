import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'deezer_service.dart';
import 'library_service.dart';
import 'music_api_service.dart';
import 'prefs.dart';
import 'app_log.dart';

/// «¿Qué está sonando?» en la radio: el título que envía la emisora (ICY),
/// el registro «Sonó en…» (últimas 20 por emisora) y guardar la canción.
class RadioNow {
  RadioNow._();

  /// Texto actual de la emisora («Aterciopelados - Bolero Falaz»), o ''.
  static final ValueNotifier<String> now = ValueNotifier<String>('');

  /// Canción confirmada con Deezer (artista, título); null si lo que envía
  /// la emisora no es una canción reconocible.
  static final ValueNotifier<(String, String)?> song =
      ValueNotifier<(String, String)?>(null);
  static final Map<String, bool> _valid = {};

  static Future<bool> _check(String a, String t) async {
    final k = '$a|$t'.toLowerCase();
    final v = _valid[k];
    if (v != null) return v;
    final ok = await DeezerService().trackExists(a, t);
    // Solo se recuerda el «sí»: un «no» puede ser un error de red.
    if (ok) _valid[k] = true;
    return ok;
  }
  static const String _prefKey = 'radio_heard_v1';

  /// Separa «Artista - Título». Null si no parece una canción (anuncios,
  /// nombre de la emisora, «En vivo»…).
  static (String, String)? parse(String text, {String station = ''}) {
    final t = text.trim();

    final m = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$').firstMatch(t);
    if (m == null) return null;
    final a = m.group(1)!.trim(), s = m.group(2)!.trim();
    if (a.length < 2 || s.length < 2) return null;
    // Solo lo que claramente no es canción (anuncios, enlaces, frecuencias).
    // «Radio Ga Ga», «Am I Evil?» o versiones en vivo sí pasan; Deezer
    // confirma después.
    final bad = RegExp(
        r'(publicidad|comercial|anuncio|www\.|http|\.com\b|\b\d{2,3}[.,]\d\s*(fm|am)\b)',
        caseSensitive: false);
    if (bad.hasMatch(a) || bad.hasMatch(s)) return null;
    // Una parte ES el nombre de la emisora (no solo comparte una palabra).
    if (station.isNotEmpty) {
      String f(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9áéíóúñ]'), '');
      final st = f(station);
      for (final part in [f(a), f(s)]) {
        if (part.length >= 4 && (st == part || st.startsWith(part) || part.startsWith(st))) {
          return null;
        }
      }
    }
    return (a, s);
  }

  /// Llega un título nuevo de la emisora [station].
  static Future<void> heard(String station, String text) async {
    now.value = text;
    song.value = null;
    final p = parse(text, station: station);
    if (p == null) return;
    if (!await _check(p.$1, p.$2)) return;
    if (now.value != text) return; // ya cambió
    song.value = p;
    try {
      final sp = await Prefs.get();
      final m = (jsonDecode(sp.getString(_prefKey) ?? '{}') as Map)
          .cast<String, dynamic>();
      final l = ((m[station] as List?) ?? []).cast<dynamic>().toList();
      if (l.isNotEmpty && (l.first as Map)['t'] == text) return;
      l.insert(0, {'t': text, 'at': DateTime.now().millisecondsSinceEpoch});
      // 200 por emisora: alcanza para aprender su estilo (Radio a la carta).
      if (l.length > 200) l.removeRange(200, l.length);
      m[station] = l;
      await sp.setString(_prefKey, jsonEncode(m));
    } catch (e) { AppLog.w('radio_now', e); }
  }

  static void reset() {
    now.value = '';
    song.value = null;
  }

  /// Lo que sonó en [station], lo más reciente primero.
  static Future<List<(String, DateTime)>> history(String station) async {
    try {
      final sp = await Prefs.get();
      final m = (jsonDecode(sp.getString(_prefKey) ?? '{}') as Map);
      return [
        for (final e in (m[station] as List?) ?? const [])
          ('${e['t']}', DateTime.fromMillisecondsSinceEpoch((e['at'] as num).toInt()))
      ];
    } catch (_) {
      return const [];
    }
  }

  /// «Radio a la carta»: los artistas que más pone [station], primero los
  /// que también están en tus gustos ([mine]).
  static Future<List<String>> dnaArtists(String station,
      {List<String> mine = const []}) async {
    final count = <String, int>{};
    final shown = <String, String>{};
    for (final e in await history(station)) {
      final p = parse(e.$1, station: station);
      if (p == null) continue;
      final k = p.$1.toLowerCase();
      shown.putIfAbsent(k, () => p.$1);
      count[k] = (count[k] ?? 0) + 1;
    }
    final mineK = {for (final m in mine) m.toLowerCase()};
    final keys = count.keys.toList()
      ..sort((a, b) {
        final ma = mineK.contains(a) ? 1 : 0, mb = mineK.contains(b) ? 1 : 0;
        if (ma != mb) return mb - ma;
        return count[b]!.compareTo(count[a]!);
      });
    return [for (final k in keys.take(25)) shown[k]!];
  }

  /// «Lo que me perdí hoy»: lo que sonó hoy en [station], en orden.
  static Future<List<Song>> missedToday(String station) async {
    final now = DateTime.now();
    final out = <Song>[];
    final seen = <String>{};
    for (final e in (await history(station)).reversed) {
      final d = e.$2;
      if (d.year != now.year || d.month != now.month || d.day != now.day) {
        continue;
      }
      final p = parse(e.$1, station: station);
      if (p == null || !seen.add('${p.$1}|${p.$2}'.toLowerCase())) continue;
      out.add(Song(title: p.$2, artist: p.$1, query: '${p.$1} ${p.$2}'));
    }
    return out;
  }

  /// Busca la canción en YouTube y la guarda en favoritas. Devuelve la
  /// canción guardada o null si no se encontró.
  static Future<Song?> save(String text) async {
    final p = parse(text);
    if (p == null || !await _check(p.$1, p.$2)) return null;
    final list = await MusicApiService().search('${p.$1} ${p.$2}');
    if (list.isEmpty) return null;
    final s = list.first;
    if (!await LibraryService.instance.isFavorite(LibraryService.keyOf(s))) {
      await LibraryService.instance.toggleFavorite(s);
    }
    return s;
  }
}
