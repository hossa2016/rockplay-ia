import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import 'block_service.dart';
import 'music_api_service.dart';
import 'stream_resolver.dart';

/// Canción guardada en el teléfono: descargada de YouTube (solo para
/// escucharla dentro de la app) o un MP3 propio importado.
class OfflineEntry {
  final Song song;
  final String path;
  final int bytes;
  final int at; // segundos desde epoch
  const OfflineEntry(this.song, this.path, this.bytes, this.at);

  Map<String, dynamic> toJson() =>
      {'s': song.toJson(), 'p': path, 'b': bytes, 't': at};
  static OfflineEntry? fromJson(dynamic j) {
    if (j is! Map) return null;
    try {
      return OfflineEntry(Song.fromJson(Map<String, dynamic>.from(j['s'] as Map)),
          j['p'] as String, (j['b'] as num).toInt(), (j['t'] as num).toInt());
    } catch (_) {
      return null;
    }
  }
}

/// Música sin internet. Los archivos quedan en la carpeta privada de la app
/// (no aparecen en la galería ni en otras apps).
class DownloadService {
  DownloadService._();
  static final DownloadService instance = DownloadService._();

  static const String _key = 'offline_v1';
  final List<OfflineEntry> _items = <OfflineEntry>[];
  bool _loaded = false;

  /// Sube cuando cambia la lista de descargas.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Descargas en curso: clave → progreso 0..1.
  final ValueNotifier<Map<String, double>> progress =
      ValueNotifier<Map<String, double>>(<String, double>{});

  static String keyOf(Song s) => s.videoId.isNotEmpty
      ? 'v:${s.videoId}'
      : 'k:${BlockService.songKeyOf(s.title, s.artist)}';

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          final o = OfflineEntry.fromJson(e);
          if (o != null && File(o.path).existsSync()) _items.add(o);
        }
      }
    } catch (_) {}
    revision.value++;
  }

  Future<void> _save() async {
    revision.value++;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, jsonEncode([for (final o in _items) o.toJson()]));
    } catch (_) {}
  }

  List<OfflineEntry> get items => List<OfflineEntry>.unmodifiable(_items);
  List<Song> get songs => [for (final o in _items) o.song];
  int get totalBytes => _items.fold(0, (a, o) => a + o.bytes);

  OfflineEntry? _find(Song s) {
    final k = keyOf(s);
    final k2 = 'k:${BlockService.songKeyOf(s.title, s.artist)}';
    for (final o in _items) {
      final ok = keyOf(o.song);
      if (ok == k) return o;
      if ('k:${BlockService.songKeyOf(o.song.title, o.song.artist)}' == k2) return o;
    }
    return null;
  }

  bool isSaved(Song s) => _find(s) != null;

  /// Archivo local de la canción, si está guardada (síncrono: lo usa el
  /// reproductor antes de buscar en YouTube).
  String? fileFor(Song s) {
    final o = _find(s);
    if (o == null) return null;
    return File(o.path).existsSync() ? o.path : null;
  }

  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/sin_internet');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  void _setProgress(String k, double? v) {
    final m = Map<String, double>.of(progress.value);
    if (v == null) {
      m.remove(k);
    } else {
      m[k] = v;
    }
    progress.value = m;
  }

  /// Descarga el audio. Lanza un texto en español si falla.
  Future<void> download(Song input) async {
    await load();
    if (input.isRadio) throw 'La radio en vivo no se puede descargar.';
    if (isSaved(input)) return;
    final k = keyOf(input);
    if (progress.value.containsKey(k)) return;
    _setProgress(k, 0);
    File? tmp;
    try {
      var song = input;
      if (song.videoId.isEmpty) {
        final api = MusicApiService();
        try {
          final q = song.query.isNotEmpty ? song.query : '${song.artist} ${song.title}';
          final id = await api.findVideoId(q);
          if (id == null) throw 'No encontré esa canción en YouTube.';
          song = song.withVideoId(id);
        } finally {
          try {
            api.dispose();
          } catch (_) {}
        }
      }
      final rs = await StreamResolver.instance.resolve(song.videoId, force: true);
      final dir = await _dir();
      final ext = rs.source.contains('webm') ? 'webm' : 'm4a';
      final path = '${dir.path}/${song.videoId}.$ext';
      tmp = File('$path.part');
      final sink = tmp.openWrite();
      final client = http.Client();
      var got = 0;
      int? total;
      // Por partes de 2 MB: YouTube frena las descargas de un solo tirón.
      const chunk = 2 * 1024 * 1024;
      try {
        while (total == null || got < total) {
          final end = got + chunk - 1;
          final req = http.Request('GET', rs.uri)
            ..headers.addAll(rs.headers)
            ..headers['Range'] = 'bytes=$got-$end';
          final res = await client.send(req).timeout(const Duration(seconds: 30));
          if (res.statusCode != 206 && res.statusCode != 200) {
            throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
          }
          final cr = res.headers['content-range'];
          if (cr != null && cr.contains('/')) {
            total = int.tryParse(cr.split('/').last);
          } else if (res.statusCode == 200) {
            total = res.contentLength;
          }
          var n = 0;
          await for (final b in res.stream) {
            sink.add(b);
            n += b.length;
            got += b.length;
            if (total != null && total > 0) _setProgress(k, got / total);
          }
          if (n == 0) break;
          if (res.statusCode == 200) break;
        }
      } finally {
        await sink.close();
        client.close();
      }
      if (got < 50000) throw 'La descarga salió vacía. Prueba de nuevo.';
      final f = await tmp.rename(path);
      _items.insert(0, OfflineEntry(song, f.path, got,
          DateTime.now().millisecondsSinceEpoch ~/ 1000));
      await _save();
    } catch (e) {
      try {
        if (tmp != null && tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      if (e is String) rethrow;
      throw 'No se pudo descargar. Revisa tu internet y prueba de nuevo.';
    } finally {
      _setProgress(k, null);
    }
  }

  /// Copia un MP3 (o similar) propio a la app. El nombre «Artista - Título»
  /// se usa para separar artista y canción.
  Future<void> importFile(String srcPath, String fileName) async {
    await load();
    final dir = await _dir();
    final clean = fileName.replaceAll(RegExp(r'\.[A-Za-z0-9]{2,4}$'), '');
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'mp3';
    final parts = clean.split(RegExp(r'\s+[-–]\s+'));
    final artist = parts.length > 1 ? parts.first.trim() : 'Mis archivos';
    final title = parts.length > 1 ? parts.sublist(1).join(' - ').trim() : clean.trim();
    final id = DateTime.now().microsecondsSinceEpoch;
    final dest = '${dir.path}/local_$id.$ext';
    final f = await File(srcPath).copy(dest);
    final song = Song(title: title, artist: artist, query: 'local:$id');
    _items.insert(0, OfflineEntry(song, f.path, f.lengthSync(),
        DateTime.now().millisecondsSinceEpoch ~/ 1000));
    await _save();
  }

  Future<void> remove(Song s) async {
    await load();
    final o = _find(s);
    if (o == null) return;
    _items.remove(o);
    try {
      File(o.path).deleteSync();
    } catch (_) {}
    await _save();
  }

  Future<void> clear() async {
    await load();
    for (final o in _items) {
      try {
        File(o.path).deleteSync();
      } catch (_) {}
    }
    _items.clear();
    await _save();
  }
}
