import 'dart:convert';
import '../models/song.dart';
import 'deezer_service.dart';
import 'music_mode.dart';
import 'song_fix.dart';
import 'prefs.dart';
import 'app_log.dart';

class LibraryService {
  LibraryService._();
  static final LibraryService instance = LibraryService._();

  // Cada modo de música tiene sus favoritas e historial.
  static String get _favKey => modeKey('favorites');
  static String get _histKey => modeKey('history');

  Future<List<Song>> _load(String key) async {
    final prefs = await Prefs.get();
    final raw = prefs.getStringList(key) ?? <String>[];
    final out = <Song>[];
    for (final s in raw) {
      try {
        out.add(Song.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (e) { AppLog.w('library_service', e); }
    }
    return out;
  }

  Future<void> _save(String key, List<Song> songs) async {
    final prefs = await Prefs.get();
    await prefs.setStringList(
      key,
      songs.map((s) => jsonEncode(s.toJson())).toList(),
    );
  }

  Future<List<Song>> favorites() => _load(_favKey);

  /// Cuántas favoritas hay en el otro modo (para el estado vacío).
  Future<int> otherModeFavoritesCount() async {
    final k = MusicModeService.general ? 'favorites' : 'g_favorites';
    return (await _load(k)).length;
  }
  Future<List<Song>> history() => _load(_histKey);

  /// Clave para favoritos e historial: el video de YouTube o, en tus MP3,
  /// su código «local:…» (antes los MP3 no tenían clave y se pisaban).
  static String keyOf(Song s) => s.videoId.isNotEmpty
      ? s.videoId
      : (s.query.startsWith('local:') ? s.query : '');

  Future<bool> isFavorite(String key) async {
    if (key.isEmpty) return false;
    final favs = await favorites();
    return favs.any((s) => keyOf(s) == key);
  }

  Future<bool> toggleFavorite(Song song) async {
    final favs = await favorites();
    final k = keyOf(song);
    final i = k.isEmpty ? -1 : favs.indexWhere((s) => keyOf(s) == k);
    if (i >= 0) {
      favs.removeAt(i);
      await _save(_favKey, favs);
      return false;
    }
    favs.insert(0, song);
    await _save(_favKey, favs);
    return true;
  }

  /// MP3 borrados del teléfono: salen de favoritos e historial (de los
  /// dos modos), para no dejar canciones que ya no suenan.
  Future<void> removeLocal(Set<String> queries) async {
    if (queries.isEmpty) return;
    for (final k in const ['favorites', 'history', 'g_favorites', 'g_history']) {
      final l = await _load(k);
      final n = l.length;
      l.removeWhere((s) => queries.contains(s.query));
      if (l.length != n) await _save(k, l);
    }
  }

  /// Completa la portada con Deezer si la canción no la trae.
  Future<Song> _withCover(Song s) async {
    // Tus MP3 no: su portada sale del archivo (y así no se gastan
    // consultas a internet, que además fallan sin conexión).
    if (s.image.isNotEmpty || s.query.startsWith('local:')) return s;
    try {
      final c = await DeezerService().coverForTrack(s.artist, s.title);
      if (c.isEmpty) return s;
      return Song(
        title: s.title,
        artist: s.artist,
        album: s.album,
        image: c,
        url: s.url,
        videoId: s.videoId,
        query: s.query,
      );
    } catch (err) {
      AppLog.w('library_service', err);
      return s;
    }
  }

  Future<void> clearHistory() => _save(_histKey, <Song>[]);

  static String _same(Song s) =>
      '${s.artist.toLowerCase().trim()}|${s.title.toLowerCase().trim()}';

  Future<void> addToHistory(Song song) async {
    song = await SongFix.verify(song);
    // Va al historial del modo donde empezó la cola (no del que esté
    // abierto si cambiaste de modo con música sonando).
    final key = playKey('history');
    final h = await _load(key);
    // Sin repetidas: misma canción aunque YouTube la dé con otro video.
    final k = keyOf(song);
    h.removeWhere((s) =>
        (k.isNotEmpty && keyOf(s) == k) || _same(s) == _same(song));
    h.insert(0, await _withCover(song));
    // Completa también algunas anteriores que quedaron sin portada.
    var fixed = 0;
    for (var i = 1; i < h.length && fixed < 6; i++) {
      if (h[i].image.isEmpty) {
        h[i] = await _withCover(h[i]);
        fixed++;
      }
    }
    // 100 (antes 50): un álbum de MP3 ya no saca todo lo demás.
    await _save(key, h.take(100).toList());
  }
}
