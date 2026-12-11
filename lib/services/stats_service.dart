import 'dart:async';
import 'dart:convert';


import '../models/song.dart';
import 'music_mode.dart';
import 'song_fix.dart';
import 'prefs.dart';
import 'app_log.dart';
import 'pref_keys.dart';

class PlayEntry {
  final int ts; // segundos desde epoch
  final String artist;
  final String title;
  final String videoId;
  final String image;
  const PlayEntry(this.ts, this.artist, this.title, this.videoId, this.image);
}

class CountItem {
  final String name;
  final int count;
  final PlayEntry? sample; // para reproducir una canción
  const CountItem(this.name, this.count, [this.sample]);
}

/// Registro local de lo que escuchas (solo en este teléfono).
class StatsService {
  StatsService._();
  static final StatsService instance = StatsService._();

  // Las escuchas de cada modo van aparte (Tus números, mixes, asistente).
  static String get _key => modeKey(PrefKeys.plays);
  MusicMode? _cacheMode;
  static const int _cap = 3000;
  List<PlayEntry>? _cache;

  static String cleanArtist(String a) => SongMeta.cleanChannel(a);

  /// Listas con escuchas aún sin guardar (se guardan en lote).
  final Map<String, List<PlayEntry>> _pending = {};
  int _unsaved = 0;
  Timer? _flushT;

  Future<List<PlayEntry>> _loadKey(String key) async {
    final p = _pending[key];
    if (p != null) return p;
    if (key == _key) return _load();
    final out = <PlayEntry>[];
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(key);
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          final l = e as List;
          out.add(PlayEntry(l[0] as int, l[1] as String, l[2] as String,
              l[3] as String, l[4] as String));
        }
      }
    } catch (e) { AppLog.w('stats_service', e); }
    return out;
  }

  Future<List<PlayEntry>> _load() async {
    final pend = _pending[_key];
    if (pend != null) {
      // Escuchas aún sin guardar de este modo: son la lista vigente.
      _cacheMode = MusicModeService.mode.value;
      return _cache = pend;
    }
    if (_cache != null && _cacheMode == MusicModeService.mode.value) {
      return _cache!;
    }
    _cacheMode = MusicModeService.mode.value;
    final out = <PlayEntry>[];
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_key);
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          final l = e as List;
          out.add(PlayEntry(l[0] as int, l[1] as String, l[2] as String,
              l[3] as String, l[4] as String));
        }
      }
    } catch (e) { AppLog.w('stats_service', e); }
    return _cache = out;
  }

  Future<void> record(Song s) async {
    // La cola es del otro modo (cambiaste con música sonando): se anota allá.
    final key = playKey(PrefKeys.plays);
    try {
      final list = await _loadKey(key);
      // Título o artista dudoso: se confirma con Deezer (SongFix).
      s = await SongFix.verify(s);
      final artist = cleanArtist(s.artist);
      list.add(PlayEntry(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        artist,
        s.title,
        s.videoId,
        s.image,
      ));
      if (list.length > _cap) list.removeRange(0, list.length - _cap);
      // En lote: cada 5 escuchas, a los 30 s o al salir de la app (antes
      // se reescribían hasta 3.000 escuchas en cada canción).
      _pending[key] = list;
      if (++_unsaved >= 5) {
        await flush();
      } else {
        _flushT?.cancel();
        _flushT = Timer(const Duration(seconds: 30), flush);
      }
    } catch (e) { AppLog.w('stats_service', e); }
  }

  /// Descarta lo pendiente sin guardarlo (antes de restaurar una copia).
  void discardPending() {
    _flushT?.cancel();
    _pending.clear();
    _unsaved = 0;
    _cache = null;
  }

  /// Guarda las escuchas pendientes.
  Future<void> flush() async {
    _flushT?.cancel();
    _unsaved = 0;
    if (_pending.isEmpty) return;
    final todo = Map<String, List<PlayEntry>>.of(_pending);
    _pending.clear();
    try {
      final sp = await Prefs.get();
      for (final e in todo.entries) {
        await sp.setString(
          e.key,
          jsonEncode([
            for (final p in e.value) [p.ts, p.artist, p.title, p.videoId, p.image]
          ]),
        );
      }
    } catch (e) { AppLog.w('stats_service', e); }
  }

  Future<void> clear() async {
    _pending.remove(_key);
    _cache = <PlayEntry>[];
    try {
      final sp = await Prefs.get();
      await sp.remove(_key);
    } catch (e) { AppLog.w('stats_service', e); }
  }

  /// Solo cuentan las canciones que sonaron al menos 30 s (si la siguiente
  /// empezó antes, fue un salto o una versión que falló). Artista y título se
  /// limpian (canales de YouTube → artista real).
  static List<PlayEntry> _real(List<PlayEntry> all) {
    final out = <PlayEntry>[];
    for (var i = 0; i < all.length; i++) {
      final p = all[i];
      if (i + 1 < all.length && all[i + 1].ts - p.ts < 30) continue;
      final m = SongMeta.split(p.title, p.artist);
      out.add(PlayEntry(p.ts, m.artist, m.title, p.videoId, p.image));
    }
    return out;
  }

  /// [days] null = todo el tiempo.
  Future<List<PlayEntry>> plays({int? days}) async {
    final all = _real(await _load());
    if (days == null) return all;
    final from = DateTime.now()
            .subtract(Duration(days: days))
            .millisecondsSinceEpoch ~/
        1000;
    return [for (final p in all) if (p.ts >= from) p];
  }

  static List<CountItem> topArtists(List<PlayEntry> plays, {int n = 10}) {
    final m = <String, int>{};
    for (final p in plays) {
      // Sin canales ni nombres basura («Kaelia Ash: "Self Destruction»).
      if (p.artist.isEmpty || !SongMeta.isPlausibleArtist(p.artist)) continue;
      m[p.artist] = (m[p.artist] ?? 0) + 1;
    }
    final l = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in l.take(n)) CountItem(e.key, e.value)];
  }

  static List<CountItem> topSongs(List<PlayEntry> plays, {int n = 10}) {
    // Versiones de la misma canción («Seven Nation Army / Rocking…»,
    // «Seven Nation Army (Live)») cuentan como una sola. Se muestra la
    // variante más escuchada.
    final m = <String, int>{};
    final variants = <String, Map<String, int>>{};
    final sample = <String, PlayEntry>{};
    for (final p in plays) {
      final k = _songKey(p.title);
      if (k.isEmpty) continue;
      m[k] = (m[k] ?? 0) + 1;
      final v = variants.putIfAbsent(k, () => <String, int>{});
      final vk = '${p.artist}|${p.title}';
      v[vk] = (v[vk] ?? 0) + 1;
      final best = sample[k];
      if (best == null ||
          v[vk]! > (v['${best.artist}|${best.title}'] ?? 0)) {
        sample[k] = p;
      }
    }
    final l = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    String clean(String t) {
      final c = t.split(RegExp(r'\s+[/|·\-–]\s+|\s*[\(\[]')).first.trim();
      return c.isEmpty ? t : c;
    }
    return [
      for (final e in l.take(n))
        CountItem('${clean(sample[e.key]!.title)} · ${sample[e.key]!.artist}',
            e.value, sample[e.key])
    ];
  }

  /// Título sin versión ni extras, para agrupar.
  static String _songKey(String title) => title
      .toLowerCase()
      .split(RegExp(r'\s+[/|·\-–]\s+|\s*[\(\[]'))
      .first
      .replaceAll(RegExp(r'[^a-z0-9áéíóúñü ]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
