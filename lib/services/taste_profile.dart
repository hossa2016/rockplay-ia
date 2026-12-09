import 'dart:convert';
import 'dart:math';

import 'app_log.dart';
import 'music_mode.dart';
import 'prefs.dart';
import '../models/song.dart';
import 'stats_service.dart';

/// Tu gusto musical, guardado (uno por modo):
/// - lo que tú escribes: qué te gusta y qué no quieres oír;
/// - lo aprendido a largo plazo: tus artistas del último año, con más
///   peso lo reciente (se recalcula como mucho una vez al día).
/// El asistente lo usa para personalizar las listas.
class TasteProfile {
  TasteProfile._();
  static final TasteProfile instance = TasteProfile._();

  static const int maxText = 400;

  String about = '';
  String avoid = '';
  List<String> _long = const [];
  DateTime? _longAt;
  String? _loadedFor;

  Future<void> load() async {
    final k = modeKey('taste_v1');
    if (_loadedFor == k) return;
    about = '';
    avoid = '';
    _long = const [];
    _longAt = null;
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(k);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        about = '${j['about'] ?? ''}';
        avoid = '${j['avoid'] ?? ''}';
        _long = [for (final a in (j['long'] as List? ?? const [])) '$a'];
        _longAt = DateTime.tryParse('${j['at'] ?? ''}');
      }
    } catch (e) { AppLog.w('taste_profile', e); }
    _loadedFor = k;
  }

  Future<void> _save() async {
    try {
      final sp = await Prefs.get();
      await sp.setString(
          modeKey('taste_v1'),
          jsonEncode({
            'about': about,
            'avoid': avoid,
            'long': _long,
            'at': _longAt?.toIso8601String(),
          }));
    } catch (e) { AppLog.w('taste_profile', e); }
  }

  Future<void> setText({required String about, required String avoid}) async {
    await load();
    this.about = _cut(about);
    this.avoid = _cut(avoid);
    await _save();
  }

  static String _cut(String s) {
    final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
    return t.length > maxText ? t.substring(0, maxText) : t;
  }

  /// Artistas de largo plazo (máx. 15). Se recalcula si pasó un día.
  Future<List<String>> longTerm({DateTime? now}) async {
    await load();
    final n = now ?? DateTime.now();
    final at = _longAt;
    if (at != null && n.difference(at) < const Duration(days: 1)) return _long;
    try {
      final plays = await StatsService.instance.plays(days: 365);
      _long = rank(plays, now: n);
      _longAt = n;
      await _save();
    } catch (e) { AppLog.w('taste_profile', e); }
    return _long;
  }

  /// Orden por escuchas con peso que baja a la mitad cada ~3 meses.
  static List<String> rank(List<PlayEntry> plays, {required DateTime now, int n = 15}) {
    final nowS = now.millisecondsSinceEpoch ~/ 1000;
    final w = <String, double>{};
    final name = <String, String>{};
    for (final p in plays) {
      if (p.artist.isEmpty || !SongMeta.isPlausibleArtist(p.artist)) continue;
      final days = max(0, nowS - p.ts) / 86400;
      final k = p.artist.toLowerCase().trim();
      name.putIfAbsent(k, () => p.artist);
      w[k] = (w[k] ?? 0) + pow(0.5, days / 90).toDouble();
    }
    final l = w.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in l.take(n)) name[e.key]!];
  }

  /// Texto para el asistente. Lo que escribiste va siempre; lo aprendido,
  /// solo si «Aprender de lo que escucho» está activo.
  Future<String> forAssistant({required bool learn}) async {
    await load();
    final b = StringBuffer();
    if (about.isNotEmpty) b.writeln('Lo que dice de su gusto (respétalo): $about');
    if (avoid.isNotEmpty) b.writeln('No quiere oír (evítalo siempre): $avoid');
    if (learn) {
      final l = await longTerm();
      if (l.isNotEmpty) {
        b.writeln('Sus artistas de siempre (último año): ${l.join(', ')}');
      }
    }
    return b.toString();
  }
}
