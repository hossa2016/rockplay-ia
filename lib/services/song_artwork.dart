import 'dart:async';
import 'dart:convert';

import '../models/song.dart';
import 'app_log.dart';
import 'deezer_service.dart';
import 'file_store.dart';
import 'prefs.dart';
import 'track_info_service.dart';
import 'json_bg.dart';

/// Carátula de una canción resuelta como en el reproductor: la de
/// TrackInfoService (Deezer/iTunes) si la canción no trae una buena
/// (vacía o un fotograma de YouTube); si no, la que trae.
class SongArtwork {
  SongArtwork._();
  // Caché en disco (sobrevive al cierre): clave → [url, ms]. «''» = sin
  // resultado (se reintenta a los 7 días).
  static final Map<String, List<dynamic>> _cache = {};
  static final Map<String, Future<String>> _pending = {};
  static bool _loaded = false;
  static Future<void>? _loading;
  static Timer? _saveT;
  static int _running = 0;
  static final List<Completer<void>> _wait = [];
  // v3: la v2 guardó carátulas de recopilatorios para siempre; se descarta.
  static const String _prefKey = 'art_cache_v3';

  /// Miniatura de YouTube o de un canal de letras: no es la carátula real.
  static bool _weak(String url) =>
      url.isEmpty || url.contains('ytimg.com') || url.contains('youtube.com') ||
      url.contains('ggpht.com') || url.contains('googleusercontent.com');

  /// ¿[url] es una carátula real (no una miniatura de video)?
  static bool isReal(String url) => !_weak(url);

  static String _noYear(String t) =>
      t.replaceFirst(RegExp(r'\s*\((19|20)\d{2}\)\s*$'), '');

  static String _key(Song s) => '${s.artist}|${s.title}'.toLowerCase();

  /// Carga la caché al arrancar (así el mini player ya tiene su carátula).
  static Future<void> warm() => _load();

  static Future<void> _load() => _loading ??= () async {
        try {
          final sp = await Prefs.get();
          if (sp.containsKey('art_cache_v2')) await sp.remove('art_cache_v2');
          final raw = await FileStore.read(_prefKey);
          if (raw != null) {
            // Unas 1.500 portadas: se leen fuera del hilo de la pantalla.
            (await JsonBg.decode(raw) as Map).forEach((k, v) {
              if (v is List && v.length == 2) _cache['$k'] = v;
            });
          }
        } catch (e) { AppLog.w('cover_art', e); }
        _loaded = true;
      }();

  static void _save() {
    _saveT?.cancel();
    _saveT = Timer(const Duration(seconds: 3), () async {
      try {
        // Las 1.500 más recientes.
        if (_cache.length > 1500) {
          final ks = _cache.keys.toList()
            ..sort((a, b) =>
                (_cache[a]![1] as num).compareTo(_cache[b]![1] as num));
          for (final k in ks.take(_cache.length - 1500)) {
            _cache.remove(k);
          }
        }
        await FileStore.write(_prefKey, jsonEncode(_cache));
      } catch (e) { AppLog.w('cover_art', e); }
    });
  }

  static String _fallback(Song s) => s.image.isNotEmpty
      ? s.image
      : (s.videoId.isNotEmpty
          ? 'https://i.ytimg.com/vi/${s.videoId}/mqdefault.jpg'
          : '');

  static String? _hit(Song s) {
    final e = _cache[_key(s)];
    if (e == null) return null;
    final url = '${e[0]}';
    final age = DateTime.now().millisecondsSinceEpoch - (e[1] as num);
    // Error de red o límite de iTunes: se reintenta en 1 hora.
    if (url == 'ERR') {
      return age > const Duration(hours: 1).inMilliseconds ? null : _fallback(s);
    }
    if (url.isEmpty && age > const Duration(days: 7).inMilliseconds) {
      return null; // «sin resultado» vencido: reintentar
    }
    return url.isEmpty ? _fallback(s) : url;
  }

  /// La mejor conocida ya, sin esperar.
  static String peek(Song s) {
    if (s.isRadio || !_weak(s.image)) return s.image;
    return (_loaded ? _hit(s) : null) ?? _fallback(s);
  }

  /// Máximo 2 búsquedas a la vez (iTunes limita las peticiones).
  static Future<T> _limited<T>(Future<T> Function() f) async {
    while (_running >= 2) {
      final c = Completer<void>();
      _wait.add(c);
      await c.future;
    }
    _running++;
    try {
      return await f();
    } finally {
      _running--;
      if (_wait.isNotEmpty) _wait.removeAt(0).complete();
    }
  }

  static Future<String> of(Song s) async {
    if (s.isRadio || !_weak(s.image)) return s.image;
    await _load();
    final hit = _hit(s);
    if (hit != null) return hit;
    final k = _key(s);
    return _pending[k] ??= _limited(() async {
      var u = '';
      var failed = false;
      // Deezer primero (límite más alto) y, si no lo tiene, iTunes.
      try {
        // Solo si el artista y el título coinciden (no el primer resultado).
        // Sin el «(2010)» que va al final de los MP3 propios.
        u = (await DeezerService().coverForTrack(s.artist, _noYear(s.title)))
            .replaceAll('250x250', '500x500');
      } catch (_) {
        failed = true;
      }
      if (u.isEmpty) {
        try {
          final i = await TrackInfoService.instance
              .fetch(s.artist, _noYear(s.title), throwOnError: true);
          u = i?.artwork ?? '';
        } catch (_) {
          failed = true;
        }
      }
      _cache[k] = [u.isEmpty && failed ? 'ERR' : u, DateTime.now().millisecondsSinceEpoch];
      if (u.isEmpty && failed) {
        _save();
        return _fallback(s);
      }
      _save();
      return u.isEmpty ? _fallback(s) : u;
    }).whenComplete(() => _pending.remove(k));
  }
}
