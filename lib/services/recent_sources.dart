import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'music_mode.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Algo que pusiste a sonar: una lista, un mix, un álbum, tus MP3…
class RecentSource {
  final String title;
  final List<Song> songs;
  const RecentSource(this.title, this.songs);
}

/// Lo último que pusiste (para los accesos rápidos de Inicio). Cada modo
/// tiene los suyos.
class RecentSources {
  RecentSources._();
  static final RecentSources instance = RecentSources._();

  static const int _max = 8;
  static const int _maxSongs = 120;

  /// Fuentes que no cuentan: ya tienen su lugar en Inicio o no son «algo
  /// que pusiste».
  static const Set<String> _skip = {
    'Seguir escuchando',
    'Búsqueda',
    'Historial',
    'Radio en vivo',
    'Despertador',
    'Favoritos', // ya es una pestaña de Mi música
    'Tu mix sin internet',
  };

  final ValueNotifier<List<RecentSource>> items =
      ValueNotifier<List<RecentSource>>(const []);
  String _loadedFor = '';

  String get _key => modeKey('recent_sources_v1');

  Future<void> load() async {
    if (_loadedFor == _key) return;
    _loadedFor = _key;
    final out = <RecentSource>[];
    try {
      final raw = (await Prefs.get()).getString(_key);
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          final m = e as Map;
          out.add(RecentSource('${m['t']}', [
            for (final s in m['s'] as List)
              Song.fromJson(Map<String, dynamic>.from(s as Map))
          ]));
        }
      }
    } catch (e) { AppLog.w('recent_sources', e); }
    items.value = out;
  }

  void add(String? title, List<Song> songs) {
    final t = (title ?? '').trim();
    if (t.isEmpty || _skip.contains(t) || songs.isEmpty) return;
    final keep = songs.length > _maxSongs ? songs.sublist(0, _maxSongs) : songs;
    final l = [
      RecentSource(t, List<Song>.of(keep)),
      for (final r in items.value)
        if (r.title != t) r
    ];
    items.value = l.length > _max ? l.sublist(0, _max) : l;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _save);
  }

  Timer? _saveTimer;

  Future<void> _save() async {
    try {
      final sp = await Prefs.get();
      await sp.setString(
          _key,
          jsonEncode([
            for (final r in items.value)
              {
                't': r.title,
                's': [for (final s in r.songs) s.toJson()]
              }
          ]));
    } catch (e) { AppLog.w('recent_sources', e); }
  }
}
