import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Artistas que el usuario no quiere escuchar. Se filtran de búsquedas,
/// mixes y DJ.
class BlockService {
  BlockService._();
  static final BlockService instance = BlockService._();

  static const String _key = 'blocked_artists_v1';
  final List<String> _names = <String>[];
  bool _loaded = false;
  static const String _showKey = 'show_blocked_v1';
  static const String _songKey = 'blocked_songs_v1';

  /// Canciones sueltas que no se quieren volver a escuchar
  /// («Título — Artista»). El artista sigue sonando con sus otras canciones.
  final List<String> _songs = <String>[];
  List<String> get songs => List<String>.unmodifiable(_songs);

  /// Si es true, los artistas bloqueados vuelven a aparecer (sin borrarlos).
  bool showBlocked = false;

  List<String> get names => List<String>.unmodifiable(_names);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    try {
      final prefs = await Prefs.get();
      _names
        ..clear()
        ..addAll(prefs.getStringList(_key) ?? const <String>[]);
      _songs
        ..clear()
        ..addAll(prefs.getStringList(_songKey) ?? const <String>[]);
      showBlocked = prefs.getBool(_showKey) ?? false;
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      // «clave|hasta|Título — Artista» (las vencidas se olvidan).
      for (final e in prefs.getStringList(_restKey) ?? const <String>[]) {
        final p = e.split('|');
        if (p.length < 3) continue;
        // La clave tiene un «|» (título|artista).
        final k = '${p[0]}|${p[1]}';
        final u = int.tryParse(p[2]) ?? 0;
        if (u <= now) continue;
        _rest[k] = u;
        if (p.length > 3) _restLabel[k] = p.sublist(3).join('|');
      }
    } catch (e) { AppLog.w('block_service', e); }
    _loaded = true;
  }

  Future<void> _save() async {
    try {
      final prefs = await Prefs.get();
      await prefs.setStringList(_key, _names);
      await prefs.setStringList(_songKey, _songs);
      await prefs.setStringList(
          _restKey, [
        for (final e in _rest.entries)
          '${e.key}|${e.value}|${_restLabel[e.key] ?? ''}'
      ]);
    } catch (e) { AppLog.w('block_service', e); }
  }

  Future<void> setShowBlocked(bool v) async {
    await ensureLoaded();
    showBlocked = v;
    try {
      final prefs = await Prefs.get();
      await prefs.setBool(_showKey, v);
    } catch (e) { AppLog.w('block_service', e); }
  }

  Future<void> add(String name) async {
    await ensureLoaded();
    final n = name.trim();
    if (n.isEmpty || _names.any((x) => norm(x) == norm(n))) return;
    _names.add(n);
    await _save();
  }

  Future<void> remove(String name) async {
    await ensureLoaded();
    _names.removeWhere((x) => x == name);
    await _save();
  }

  static String songLabel(Song s) => '${s.title} — ${s.artist}';

  /// Clave de una canción: título sin versión («(Live)», «/ Remaster»)
  /// y artista, normalizados.
  static String songKeyOf(String title, String artist) {
    final t = title
        .split(RegExp(r'\s+[/|·\-–]\s+|\s*[\(\[]'))
        .first;
    return '${norm(t)}|${normName(artist)}';
  }

  String _keyOfLabel(String l) {
    final i = l.lastIndexOf(' — ');
    return i < 0 ? norm(l) : songKeyOf(l.substring(0, i), l.substring(i + 3));
  }

  Future<void> addSong(Song song) async {
    await ensureLoaded();
    final k = songKeyOf(song.title, song.artist);
    if (_songs.any((x) => _keyOfLabel(x) == k)) return;
    _songs.add(songLabel(song));
    await _save();
  }

  Future<void> removeSong(String label) async {
    await ensureLoaded();
    _songs.removeWhere((x) => x == label);
    await _save();
  }

  /// Canciones «en descanso»: clave → hasta cuándo (segundos epoch).
  final Map<String, int> _rest = <String, int>{};
  final Map<String, String> _restLabel = <String, String>{};

  /// Canciones en descanso: clave, «Título — Artista» y hasta cuándo.
  List<(String, String, DateTime)> get rested {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return [
      for (final e in _rest.entries)
        if (e.value > now)
          (
            e.key,
            _restLabel[e.key] ?? e.key.replaceFirst('|', ' — '),
            DateTime.fromMillisecondsSinceEpoch(e.value * 1000)
          )
    ];
  }

  Future<void> unrestKey(String key) async {
    await ensureLoaded();
    _rest.remove(key);
    _restLabel.remove(key);
    await _save();
  }
  static const String _restKey = 'rested_songs_v1';

  /// La canción no suena durante [days] días; luego vuelve sola.
  Future<void> rest(Song s, {int days = 30}) async {
    await ensureLoaded();
    final until = DateTime.now()
            .add(Duration(days: days))
            .millisecondsSinceEpoch ~/
        1000;
    final k = songKeyOf(s.title, s.artist);
    _rest[k] = until;
    _restLabel[k] = songLabel(s);
    await _save();
  }

  Future<void> unrest(Song s) async {
    await ensureLoaded();
    _rest.remove(songKeyOf(s.title, s.artist));
    await _save();
  }

  bool _rested(Song s) {
    if (_rest.isEmpty) return false;
    final u = _rest[songKeyOf(s.title, s.artist)];
    return u != null && u > DateTime.now().millisecondsSinceEpoch ~/ 1000;
  }

  bool _songBlocked(Song s) {
    if (_rested(s)) return true;
    if (_songs.isEmpty) return false;
    final k = songKeyOf(s.title, s.artist);
    return _songs.any((x) => _keyOfLabel(x) == k);
  }

  /// Minúsculas, sin acentos y solo letras/números.
  static String norm(String s) {
    // Rápido (se usa con miles de canciones): sin expresiones por letra.
    const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
    const to = 'aaaaaeeeeiiiiooooouuuunc';
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      if ((r >= 97 && r <= 122) || (r >= 48 && r <= 57)) {
        b.writeCharCode(r);
      } else if (r > 127) {
        final i = from.indexOf(String.fromCharCode(r));
        if (i >= 0) b.write(to[i]);
      }
    }
    return b.toString();
  }

  /// Quita "the/los/las/el/la" iniciales para comparar nombres de artistas.
  static String normName(String s) => norm(
      s.toLowerCase().replaceFirst(RegExp(r'^(the|los|las|el|la)\s+'), ''));

  /// ¿La canción es de (o con) un artista bloqueado? Revisa también colaboraciones
  /// como "Sido feat. Alpa Gun" o "A, B & C".
  bool isBlockedSong(Song s) {
    // «Mostrar bloqueados» no despierta las canciones en descanso.
    if (_rested(s)) return true;
    if (showBlocked) return false;
    if (_songBlocked(s)) return true;
    if (_names.isEmpty) return false;
    if (isBlockedAuthor(s.artist)) return true;
    final parts = s.artist.split(RegExp(r'\s*(,|&|/|\+|\bfeat\.?|\bft\.?|\bx\b|\by\b|\band\b)\s*', caseSensitive: false));
    for (final p in parts) {
      if (p.trim().isNotEmpty && isBlockedAuthor(p)) return true;
    }
    // Videos subidos por otro canal: "Alpa Gun - Canción"
    final dash = s.title.split(RegExp(r'\s[-–—]\s'));
    if (dash.length > 1) {
      for (final p in dash.first.split(RegExp(r'\s*(,|&|/|\+|\bfeat\.?|\bft\.?|\bx\b)\s*', caseSensitive: false))) {
        if (p.trim().isNotEmpty && isBlockedAuthor(p)) return true;
      }
    }
    // Colaboraciones escritas en el título: "Canción (feat. Alpa Gun)"
    final m = RegExp(r'\((?:feat\.?|ft\.?|con|with)\s+([^)]+)\)', caseSensitive: false).firstMatch(s.title);
    if (m != null && isBlockedAuthor(m.group(1)!)) return true;
    return false;
  }

  /// Quita de la lista las canciones de artistas bloqueados.
  List<Song> filter(List<Song> songs) =>
      (showBlocked || (_names.isEmpty && _songs.isEmpty))
          ? songs
          : songs.where((s) => !isBlockedSong(s)).toList();

  /// ¿El canal [author] corresponde a un artista bloqueado?
  bool isBlockedAuthor(String author) {
    if (_names.isEmpty) return false;
    final a = normName(author
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), ''));
    if (a.isEmpty) return false;
    for (final n in _names) {
      final b = normName(n);
      if (b.isEmpty) continue;
      if (a == b) return true;
      if (b.length >= 6 && a.contains(b)) return true;
    }
    return false;
  }
}


/// Videos que YouTube no deja reproducir aquí: se recuerdan y se ocultan.
class BadVideos {
  static const String _key = 'bad_videos_v1';
  static final Set<String> ids = <String>{};
  /// id → «Título — Artista» (para mostrar cuáles son).
  static final Map<String, String> names = <String, String>{};
  static const String _nameKey = 'bad_names_v1';
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await Prefs.get();
      ids.addAll(prefs.getStringList(_key) ?? const <String>[]);
      for (final l in prefs.getStringList(_nameKey) ?? const <String>[]) {
        final i = l.indexOf('\t');
        if (i > 0) names[l.substring(0, i)] = l.substring(i + 1);
      }
    } catch (e) { AppLog.w('block_service', e); }
  }

  static Future<void> add(String id, {String title = '', String artist = ''}) async {
    if (id.isEmpty) return;
    final label = title.isEmpty ? '' : (artist.isEmpty ? title : '$title — $artist');
    final isNew = ids.add(id);
    if (!isNew && (label.isEmpty || names.containsKey(id))) return;
    if (label.isNotEmpty) names[id] = label;
    try {
      final prefs = await Prefs.get();
      await prefs.setStringList(_nameKey, [
        for (final e in names.entries.toList().reversed.take(400).toList().reversed)
          '${e.key}\t${e.value}'
      ]);
      var list = ids.toList();
      if (list.length > 1500) list = list.sublist(list.length - 1500);
      await prefs.setStringList(_key, list);
    } catch (e) { AppLog.w('block_service', e); }
  }

  static Future<void> clear() async {
    ids.clear();
    names.clear();
    try {
      final prefs = await Prefs.get();
      await prefs.remove(_key);
      await prefs.remove(_nameKey);
    } catch (e) { AppLog.w('block_service', e); }
  }
}


/// Registro corto de canciones saltadas y su motivo (para diagnóstico).
class SkipLog {
  static final List<String> entries = <String>[];
  static void add(String s) {
    final t = DateTime.now();
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    entries.insert(0, '$hh:$mm  $s');
    if (entries.length > 40) entries.removeRange(40, entries.length);
  }
}


/// Último motivo por el que la música se detuvo sola (se guarda para verlo
/// después, aunque la app se haya cerrado).
class StopLog {
  static const String _key = 'last_stop_v1';
  static final ValueNotifier<String?> last = ValueNotifier<String?>(null);

  static Future<void> load() async {
    try {
      final prefs = await Prefs.get();
      last.value = prefs.getString(_key);
    } catch (e) { AppLog.w('block_service', e); }
  }

  static Future<void> record(String reason) async {
    final n = DateTime.now();
    final h = n.hour.toString().padLeft(2, '0');
    final m = n.minute.toString().padLeft(2, '0');
    final text = '$h:$m|$reason';
    last.value = text;
    try {
      final prefs = await Prefs.get();
      await prefs.setString(_key, text);
    } catch (e) { AppLog.w('block_service', e); }
  }

  static Future<void> clear() async {
    last.value = null;
    try {
      final prefs = await Prefs.get();
      await prefs.remove(_key);
    } catch (e) { AppLog.w('block_service', e); }
  }
}
