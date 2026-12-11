import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart'
    show readMetadata, PictureType;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import 'block_service.dart';
import 'music_api_service.dart';
import 'stream_resolver.dart';
import 'prefs.dart';
import 'music_mode.dart';
import 'library_service.dart';
import 'playlist_service.dart';
import 'app_log.dart';
import 'pref_keys.dart';

/// Canción guardada en el teléfono: descargada de YouTube (solo para
/// escucharla dentro de la app) o un MP3 propio importado.
class OfflineEntry {
  final Song song;
  final String path;
  final int bytes;
  final int at; // segundos desde epoch
  /// Dónde se guardó: 'rock' (RockPlay IA), 'general' (Pulso) o '' en las
  /// guardadas antes de separar (esas se ven en los dos).
  final String mode;
  /// Ya se leyeron los datos internos del archivo (álbum, año, portada).
  final bool tagged;
  const OfflineEntry(this.song, this.path, this.bytes, this.at,
      [this.mode = '', this.tagged = false]);

  Map<String, dynamic> toJson() => {
        's': song.toJson(),
        'p': path,
        'b': bytes,
        't': at,
        if (mode.isNotEmpty) 'm': mode,
        if (tagged) 'g': 1,
      };
  static OfflineEntry? fromJson(dynamic j) {
    if (j is! Map) return null;
    try {
      return OfflineEntry(Song.fromJson(Map<String, dynamic>.from(j['s'] as Map)),
          j['p'] as String, (j['b'] as num).toInt(), (j['t'] as num).toInt(),
          (j['m'] as String?) ?? '',
          j['g'] == 1);
    } catch (err) {
      AppLog.w('download_service', err);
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

  final Set<String> _cancel = <String>{};

  /// Detiene una descarga en curso (se revisa entre partes).
  void cancel(String key) => _cancel.add(key);

  void _checkCancel(String k) {
    if (_cancel.remove(k)) throw 'cancelada';
  }

  static String keyOf(Song s) => s.videoId.isNotEmpty
      ? 'v:${s.videoId}'
      : 'k:${BlockService.songKeyOf(s.title, s.artist)}';

  Future<File> _indexFile() async =>
      File('${(await _dir()).path}/indice.json');

  /// Lee la lista desde su propio archivo (rápido incluso con miles de
  /// canciones; ya no se revisa archivo por archivo al arrancar).
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _indexFile();
      String? raw;
      if (await f.exists()) {
        raw = await f.readAsString();
      } else {
        // Versiones anteriores la guardaban en las preferencias.
        final sp = await Prefs.get();
        raw = sp.getString(_key);
        if (raw != null) {
          await f.writeAsString(raw);
          await sp.remove(_key);
        }
      }
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          final o = OfflineEntry.fromJson(e);
          if (o != null) _items.add(o);
        }
      }
    } catch (e) { AppLog.w('download_service', e); }
    await _tagOld();
    // MP3 con el año y la pista al principio del nombre: se arreglan una vez.
    var fixed = false;
    for (var i = 0; i < _items.length; i++) {
      final o = _items[i];
      if (!isMp3(o)) continue;
      final c = _cleanSong(o.song);
      if (!identical(c, o.song)) {
        _items[i] = OfflineEntry(c, o.path, o.bytes, o.at, o.mode, o.tagged);
        fixed = true;
      }
    }
    if (fixed) {
      try {
        final f = await _indexFile();
        await f.writeAsString(jsonEncode([for (final o in _items) o.toJson()]));
      } catch (e) { AppLog.w('download_service', e); }
    }
    _reindex();
    revision.value++;
    // Álbum, año y portada de los MP3 que ya tenías (en segundo plano).
    unawaited(Future<void>.delayed(const Duration(seconds: 8), tagOld)
        .then((_) => nameOld()));
  }

  /// Las canciones (de internet y MP3) guardadas antes de separar se
  /// reparten según dónde las escuchaste (RockPlay IA o Pulso). Si sonaron
  /// en los dos o en ninguno, se siguen viendo en los dos.
  Future<void> _tagOld() async {
    if (!_items.any((o) => o.mode.isEmpty)) return;
    try {
      final sp = await Prefs.get();
      Set<String> keys(String k) {
        final out = <String>{};
        final raw = sp.getString(k);
        if (raw == null) return out;
        for (final e in jsonDecode(raw) as List) {
          final l = e as List;
          final vid = '${l.length > 3 ? l[3] : ''}';
          if (vid.isNotEmpty) out.add('v:$vid');
          out.add('k:${BlockService.songKeyOf('${l[2]}', '${l[1]}')}');
        }
        return out;
      }
      final rock = keys(PrefKeys.plays), gen = keys(PrefKeys.general(PrefKeys.plays));
      var changed = false;
      for (var i = 0; i < _items.length; i++) {
        final o = _items[i];
        if (o.mode.isNotEmpty) continue;
        final ks = {keyOf(o.song), _altKey(o.song)};
        final inR = ks.any(rock.contains), inG = ks.any(gen.contains);
        if (inR == inG) continue;
        _items[i] = OfflineEntry(o.song, o.path, o.bytes, o.at,
            inR ? MusicMode.rock.name : MusicMode.general.name, o.tagged);
        changed = true;
      }
      if (changed) {
        final f = await _indexFile();
        await f.writeAsString(jsonEncode([for (final o in _items) o.toJson()]));
      }
    } catch (e) { AppLog.w('download_service', e); }
  }

  Timer? _saveTimer;

  /// Guarda el índice (agrupando cambios seguidos, p. ej. al importar
  /// muchos MP3).
  Future<void> _save() async {
    _reindex();
    revision.value++;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () async {
      try {
        final f = await _indexFile();
        await f.writeAsString(jsonEncode([for (final o in _items) o.toJson()]));
      } catch (e) { AppLog.w('download_service', e); }
    });
  }

  // Índices: buscar una canción ya no recorre toda la lista.
  final Map<String, OfflineEntry> _byKey = <String, OfflineEntry>{};
  List<OfflineEntry> _mp3 = const [];
  List<OfflineEntry> _web = const [];
  int _bytes = 0;

  static String _altKey(Song s) =>
      'k:${BlockService.songKeyOf(s.title, s.artist)}';

  void _reindex() {
    _byKey.clear();
    _normText.clear();
    final mp3 = <OfflineEntry>[], web = <OfflineEntry>[];
    var bytes = 0;
    for (final o in _items) {
      if (o.song.query.startsWith('local:')) _byKey['q:${o.song.query}'] = o;
      _byKey.putIfAbsent(keyOf(o.song), () => o);
      _byKey.putIfAbsent(_altKey(o.song), () => o);
      (isMp3(o) ? mp3 : web).add(o);
      bytes += o.bytes;
    }
    _mp3 = mp3;
    _web = web;
    _bytes = bytes;
  }

  List<OfflineEntry> get items => List<OfflineEntry>.unmodifiable(_items);

  /// MP3 propios (agregados desde el teléfono) o bajadas de internet.
  static bool isMp3(OfflineEntry o) => o.song.query.startsWith('local:');
  /// Cada canción (de internet o MP3) se ve solo en el modo donde se
  /// guardó: RockPlay IA o Pulso.
  List<OfflineEntry> itemsOf({required bool mp3}) {
    final m = MusicModeService.mode.value.name;
    final c = _cache[mp3];
    if (c != null && c.$1 == m && c.$2 == revision.value) return c.$3;
    final l = [
      for (final o in mp3 ? _mp3 : _web)
        if (o.mode.isEmpty || o.mode == m) o
    ];
    _cache[mp3] = (m, revision.value, l);
    return l;
  }

  final Map<bool, (String, int, List<OfflineEntry>)> _cache = {};

  /// ¿Hay canciones de antes (sin modo) que se ven en los dos?
  int sharedCount({required bool mp3}) => (mp3 ? _mp3 : _web)
      .where((o) => o.mode.isEmpty)
      .length;

  /// Deja las canciones de antes solo en el modo actual.
  Future<void> claimShared({required bool mp3}) async {
    final m = MusicModeService.mode.value.name;
    for (var i = 0; i < _items.length; i++) {
      final o = _items[i];
      if (o.mode.isEmpty && isMp3(o) == mp3) {
        _items[i] = OfflineEntry(o.song, o.path, o.bytes, o.at, m, o.tagged);
      }
    }
    await _save();
  }
  List<Song> get songs => [for (final o in _items) o.song];
  int get totalBytes => _bytes;
  int totalBytesOf({required bool mp3}) =>
      itemsOf(mp3: mp3).fold(0, (a, o) => a + o.bytes);

  /// ¿Esta canción ya suena sin internet (descargada o MP3 propio)?
  bool isOffline(Song s) => _find(s) != null;

  OfflineEntry? _find(Song s) =>
      (s.query.startsWith('local:') ? _byKey['q:${s.query}'] : null) ??
      _byKey[keyOf(s)] ??
      _byKey[_altKey(s)];

  /// Nombres de archivo como «2010 - 0 - 13 - Canción»: el año pasa al
  /// final («Canción (2010)») y se quitan disco y número de pista.
  static (String, String) cleanName(String title, String artist) =>
      cleanLocalName(title, artist);

  static Song _cleanSong(Song s) {
    final (t, a) = cleanName(s.title, s.artist);
    if (t == s.title && a == s.artist) return s;
    return Song(
        title: t,
        artist: a,
        album: s.album,
        image: s.image,
        url: s.url,
        videoId: s.videoId,
        query: s.query,
        durationMs: s.durationMs);
  }

  bool isSaved(Song s) => _find(s) != null;

  // Texto sin tildes de cada canción, preparado una sola vez.
  final Map<String, String> _normText = <String, String>{};

  /// Canciones del teléfono (modo actual) que tienen todas las [words].
  List<Song> search(List<String> words) {
    if (words.isEmpty) return const [];
    final out = <Song>[];
    for (final mp3 in const [true, false]) {
      for (final o in itemsOf(mp3: mp3)) {
        final t = _normText[o.path] ??= BlockService.norm(
            '${o.song.title} ${o.song.artist} ${o.song.album}');
        if (words.every(t.contains)) out.add(o.song);
      }
    }
    return out;
  }

  /// Archivo local de la canción, si está guardada (síncrono: lo usa el
  /// reproductor antes de buscar en YouTube). Solo se revisa ese archivo.
  String? fileFor(Song s) {
    final o = _find(s);
    if (o == null) return null;
    if (File(o.path).existsSync()) return o.path;
    // Se borró por fuera de la app: se quita de la lista.
    _items.remove(o);
    unawaited(_save());
    return null;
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
    _cancel.remove(k);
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
          } catch (e) { AppLog.w('download_service', e); }
        }
      }
      _checkCancel(k);
      var rs = await StreamResolver.instance.resolve(song.videoId, force: true);
      _checkCancel(k);
      final dir = await _dir();
      final ext = rs.source.contains('webm') ? 'webm' : 'm4a';
      final path = '${dir.path}/${song.videoId}.$ext';
      tmp = File('$path.part');
      if (tmp.existsSync()) tmp.deleteSync();
      final sink = tmp.openWrite();
      final client = http.Client();
      var got = 0;
      int? total = int.tryParse(rs.uri.queryParameters['clen'] ?? '');
      // Por partes de 1 MB. En los servidores de YouTube la parte va en la
      // dirección («&range=»): así no frenan la descarga a la velocidad de
      // reproducción, que era lo que la dejaba «descargando» sin avanzar.
      const chunk = 1024 * 1024;
      var fails = 0;
      try {
        while (total == null || got < total) {
          _checkCancel(k);
          var end = got + chunk - 1;
          if (total != null && end >= total) end = total - 1;
          final gv = rs.uri.host.contains('googlevideo');
          final uri = gv
              ? rs.uri.replace(queryParameters: {
                  ...rs.uri.queryParameters,
                  'range': '$got-$end',
                })
              : rs.uri;
          final headers = <String, String>{
            ...rs.headers,
            if (!gv) 'Range': 'bytes=$got-$end',
          };
          http.Response res;
          try {
            res = await client
                .get(uri, headers: headers)
                .timeout(const Duration(seconds: 25));
          } catch (err) {
            AppLog.w('download_service', err);
            if (++fails > 3) throw 'Se cortó la conexión. Prueba de nuevo.';
            continue;
          }
          if (res.statusCode == 403 || res.statusCode == 410) {
            // Dirección vencida: se pide una nueva y se sigue donde iba.
            if (++fails > 3) {
              throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
            }
            StreamResolver.instance.invalidate(song.videoId);
            rs = await StreamResolver.instance.resolve(song.videoId, force: true);
            total ??= int.tryParse(rs.uri.queryParameters['clen'] ?? '');
            continue;
          }
          if (res.statusCode != 200 && res.statusCode != 206) {
            throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
          }
          final cr = res.headers['content-range'];
          if (total == null && cr != null && cr.contains('/')) {
            total = int.tryParse(cr.split('/').last);
          }
          final bytes = res.bodyBytes;
          if (bytes.isEmpty) break;
          // Respuesta completa sin partes (otro servidor): es el archivo entero.
          // Si el servidor no hizo caso a la parte y mandó todo, se termina
          // ahí (antes podía repetir el archivo entero sin fin).
          final whole = (!gv && res.statusCode == 200) || bytes.length > chunk * 1.5;
          sink.add(bytes);
          got += bytes.length;
          fails = 0;
          if (total != null && total > 0) {
            _setProgress(k, (got / total).clamp(0.0, 1.0));
          }
          if (whole) break;
          if (total == null && bytes.length < chunk) break;
        }
      } finally {
        await sink.close();
        client.close();
      }
      if (got < 50000) throw 'La descarga salió vacía. Prueba de nuevo.';
      final f = await tmp.rename(path);
      _items.insert(0, OfflineEntry(song, f.path, got,
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          MusicModeService.mode.value.name));
      await _save();
    } catch (e) {
      try {
        if (tmp != null && tmp.existsSync()) tmp.deleteSync();
      } catch (e) { AppLog.w('download_service', e); }
      if (e is String) rethrow;
      throw 'No se pudo descargar. Revisa tu internet y prueba de nuevo.';
    } finally {
      _setProgress(k, null);
    }
  }

  /// Copia un MP3 (o similar) propio a la app. El nombre «Artista - Título»
  /// se usa para separar artista y canción.
  /// Copia un MP3 a «Mis MP3» y devuelve la canción ya con sus datos.
  Future<Song> importFile(String srcPath, String fileName) async {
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
    var song = _cleanSong(Song(title: title, artist: artist, query: 'local:$id'));
    final cover = await _coverPath(song);
    // Un MP3 dañado puede trabar la lectura de sus datos internos: pasado
    // el tiempo se carga sin ellos (antes la carga quedaba esperando).
    final tags = await _readTags([(f.path, cover)])
        .timeout(const Duration(seconds: 15), onTimeout: () {
      AppLog.w('download_service', 'Datos internos de «$fileName»: tardó demasiado');
      return const [];
    });
    if (tags.isNotEmpty) {
      song = _withTags(song, tags.first);
      if (tags.first.$3) song = _withImage(song, cover);
    }
    _items.insert(0, OfflineEntry(song, f.path, f.lengthSync(),
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        MusicModeService.mode.value.name, true));
    await _save();
    return song;
  }

  // --- Datos internos del MP3 (álbum, año y portada) ---

  Future<String> _coverPath(Song s) async {
    final d = Directory('${(await _dir()).path}/portadas');
    if (!d.existsSync()) d.createSync(recursive: true);
    final id = s.query.replaceFirst('local:', '');
    return '${d.path}/$id.jpg';
  }

  /// Lee las etiquetas en segundo plano (no traba la pantalla). Devuelve
  /// por archivo: álbum, año y si guardó la portada.
  static Future<List<(String, int, bool, String, String)>> _readTags(
      List<(String, String)> files,
      {bool images = true}) async {
    try {
      return await Isolate.run(() {
        final out = <(String, int, bool, String, String)>[];
        for (final (path, cover) in files) {
          try {
            final m = readMetadata(File(path), getImage: images);
            var wrote = false;
            if (m.pictures.isNotEmpty) {
              final pics = m.pictures;
              final front = pics.firstWhere(
                  (p) => p.pictureType == PictureType.coverFront,
                  orElse: () => pics.first);
              if (front.bytes.length > 1000) {
                File(cover).writeAsBytesSync(front.bytes);
                wrote = true;
              }
            }
            out.add(((m.album ?? '').trim(), m.year?.year ?? 0, wrote,
                (m.title ?? '').trim(), (m.artist ?? '').trim()));
          } catch (err) {
            AppLog.w('download_service', err);
            out.add(('', 0, false, '', ''));
          }
        }
        return out;
      });
    } catch (err) {
      AppLog.w('download_service', err);
      return const [];
    }
  }

  static final RegExp _hasYear = RegExp(r'\((19|20)\d{2}\)\s*$');

  /// Nombre interno que sirve (no «Track 01», «Unknown», vacío…).
  static bool _goodTag(String v) =>
      v.length >= 2 &&
      v.length <= 120 &&
      !RegExp(r'^(track|pista)\s*\d+$|^unknown|^desconocido|^artista desconocido|^various|^varios|^\d+$',
              caseSensitive: false)
          .hasMatch(v);

  /// Título y artista de las etiquetas del MP3, si son buenos (suelen estar
  /// mejor escritos que el nombre del archivo).
  static Song _withNames(Song s, String title, String artist) {
    if (!_goodTag(title) || !_goodTag(artist)) return s;
    final (t, a) = cleanName(title, artist);
    if (t.isEmpty || a.isEmpty) return s;
    final y = _hasYear.firstMatch(s.title)?.group(0)?.trim();
    final nt = y != null && !_hasYear.hasMatch(t) ? '$t $y' : t;
    if (nt == s.title && a == s.artist) return s;
    return Song(
        title: nt,
        artist: a,
        album: s.album,
        image: s.image,
        url: s.url,
        videoId: s.videoId,
        query: s.query,
        durationMs: s.durationMs);
  }

  @visibleForTesting
  static Song namesFromTags(Song s, String title, String artist) =>
      _withNames(s, title, artist);

  Song _withTags(Song s, (String, int, bool, String, String) t) {
    final (album, year, cover, tTitle, tArtist) = t;
    s = _withNames(s, tTitle, tArtist);
    var title = s.title;
    if (year > 1900 && !_hasYear.hasMatch(title)) title = '$title ($year)';
    return Song(
        title: title,
        artist: s.artist,
        album: album.isNotEmpty ? album : s.album,
        image: cover ? '' : s.image, // se completa abajo
        url: s.url,
        videoId: s.videoId,
        query: s.query,
        durationMs: s.durationMs);
  }

  bool _tagging = false;

  /// Una vez, en segundo plano: lee álbum, año y portada de los MP3 que ya
  /// tenías. De a 25 para no gastar memoria. Cada resultado se aplica a su
  /// archivo (por la ruta, no por la posición en la lista, que puede cambiar
  /// si agregas o borras mientras tanto). Si una tanda falla, se reintenta
  /// la próxima vez que abras la app. La lista se redibuja al terminar.
  Future<void> tagOld() async {
    if (_tagging) return;
    _tagging = true;
    final tries = <String, int>{};
    var changed = false;
    try {
      while (true) {
        final batch = <OfflineEntry>[
          for (final o in _items)
            if (isMp3(o) && !o.tagged && (tries[o.path] ?? 0) < 1) o
        ].take(25).toList();
        if (batch.isEmpty) break;
        final files = <(String, String)>[
          for (final o in batch) (o.path, await _coverPath(o.song))
        ];
        final tags = await _readTags(files);
        if (tags.length != batch.length) {
          // Falló la tanda entera: se deja para la próxima vez.
          for (final o in batch) {
            tries[o.path] = 1;
          }
          continue;
        }
        for (var j = 0; j < batch.length; j++) {
          final i = _items.indexWhere((x) => x.path == batch[j].path);
          if (i < 0) continue; // se borró mientras tanto
          final o = _items[i];
          var song = _withTags(o.song, tags[j]);
          if (tags[j].$3) song = _withImage(song, files[j].$2);
          _items[i] = OfflineEntry(song, o.path, o.bytes, o.at, o.mode, true);
          changed = true;
        }
        // Se guarda el avance sin redibujar la lista en cada tanda.
        try {
          final f = await _indexFile();
          await f.writeAsString(
              jsonEncode([for (final o in _items) o.toJson()]));
        } catch (e) { AppLog.w('download_service', e); }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    } finally {
      _tagging = false;
      if (changed) {
        _reindex();
        revision.value++;
      }
    }
  }

  bool _naming = false;

  /// Una vez: los MP3 que ya tenías toman título y artista de sus
  /// etiquetas internas (antes salían del nombre del archivo). Sin
  /// portadas: solo lee los nombres.
  Future<void> nameOld() async {
    if (_naming) return;
    _naming = true;
    var changed = false;
    try {
      final sp = await Prefs.get();
      if (sp.getBool('mp3_names_v1') ?? false) return;
      final all = [for (final o in _items) if (isMp3(o)) o];
      for (var k = 0; k < all.length; k += 40) {
        final batch = all.skip(k).take(40).toList();
        final tags = await _readTags(
            [for (final o in batch) (o.path, '')], images: false);
        if (tags.length != batch.length) return; // se reintenta otro día
        for (var j = 0; j < batch.length; j++) {
          final i = _items.indexWhere((x) => x.path == batch[j].path);
          if (i < 0) continue;
          final o = _items[i];
          final song = _withNames(o.song, tags[j].$4, tags[j].$5);
          if (identical(song, o.song)) continue;
          _items[i] = OfflineEntry(song, o.path, o.bytes, o.at, o.mode, o.tagged);
          changed = true;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      if (changed) {
        final f = await _indexFile();
        await f.writeAsString(
            jsonEncode([for (final o in _items) o.toJson()]));
      }
      await sp.setBool('mp3_names_v1', true);
    } catch (e) {
      AppLog.w('download_service', e);
    } finally {
      _naming = false;
      if (changed) {
        _reindex();
        revision.value++;
      }
    }
  }

  static Song _withImage(Song s, String image) => Song(
      title: s.title,
      artist: s.artist,
      album: s.album,
      image: image,
      url: s.url,
      videoId: s.videoId,
      query: s.query,
      durationMs: s.durationMs);

  /// Ruta para una grabación nueva («grabar mientras suena»).
  Future<String> newRecordingPath() async {
    final dir = await _dir();
    return '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
  }

  Future<void> addRecorded(Song song, String path, int bytes) async {
    await load();
    final old = _find(song);
    if (old != null) _items.remove(old);
    // Grabada mientras sonaba: queda en el modo de esa cola.
    _items.insert(0, OfflineEntry(song, path, bytes,
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        MusicModeService.playMode.name));
    await _save();
  }

  Future<void> remove(Song s) async {
    await load();
    final o = _find(s);
    if (o == null) return;
    _items.remove(o);
    try {
      File(o.path).deleteSync();
    } catch (e) { AppLog.w('download_service', e); }
    _deleteCover(o);
    await _save();
    _forgetLocal({o.song.query});
  }

  /// Un MP3 borrado sale también de favoritos, historial y listas.
  void _forgetLocal(Set<String> queries) {
    final q = {for (final x in queries) if (x.startsWith('local:')) x};
    if (q.isEmpty) return;
    unawaited(LibraryService.instance.removeLocal(q));
    unawaited(PlaylistService.instance.removeLocal(q));
  }

  /// La portada sacada del MP3 se borra con él.
  void _deleteCover(OfflineEntry o) {
    final img = o.song.image;
    if (!img.contains('/portadas/')) return;
    try {
      File(img).deleteSync();
    } catch (e) { AppLog.w('download_service', e); }
  }

  Future<void> clear({bool? mp3}) async {
    await load();
    final gone = [for (final o in _items) if (mp3 == null || isMp3(o) == mp3) o];
    for (final o in gone) {
      try {
        File(o.path).deleteSync();
      } catch (e) { AppLog.w('download_service', e); }
      _deleteCover(o);
      _items.remove(o);
    }
    await _save();
    _forgetLocal({for (final o in gone) o.song.query});
  }
}
