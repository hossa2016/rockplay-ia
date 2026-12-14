import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'embed_bridge.dart';
import 'json_bg.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Cómo se guarda el caché (portadas y datos de artistas; nunca música).
enum CacheMode { off, unlimited, limit, favorites }

/// Caché en disco de portadas y respuestas de internet, configurable.
class DataSaver {
  DataSaver._();
  static final DataSaver instance = DataSaver._();

  static const List<int> limitsMb = [50, 100, 250, 500, 1000];

  CacheMode mode = CacheMode.limit;
  int limitMb = 250;
  bool noMobileImages = false;
  /// Con datos móviles, el video escondido de YouTube va pequeño (YouTube
  /// baja la calidad y gasta ~3 veces menos). Puede sonar un poco peor.
  bool lowVideoMobile = true;
  /// true mientras toca el video pequeño (lo lee EmbedOverlay).
  final ValueNotifier<bool> smallVideo = ValueNotifier<bool>(false);

  /// Permitir la vista «Video» del reproductor con datos móviles (gasta
  /// más mientras se ve). Apagado: con datos solo Portada y Disco.
  bool videoOnMobile = false;

  /// Recalcula [smallVideo] y si se puede elegir la vista «Video» (al
  /// cambiar de canción o de ajuste).
  Future<void> checkVideoSize() async {
    final wifi = await onWifi();
    smallVideo.value = lowVideoMobile && !wifi;
    EmbedBridge.instance.videoViewAllowed.value = wifi || videoOnMobile;
  }
  static const List<int> mixSongOptions = [50, 100, 200, 300, 500];
  static const List<int> mixArtistOptions = [10, 20, 40, 70, 100];
  int mixSongs = 500;
  int mixArtists = 100;

  Directory? _dir;
  String _dirError = '';
  bool _keepLoaded = false;
  Set<String> _keep = <String>{};

  Future<void>? _loading;

  Future<void> load() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    try {
      final sp = await Prefs.get();
      final m = sp.getString('ds_mode');
      mode = CacheMode.values
          .firstWhere((e) => e.name == m, orElse: () => CacheMode.limit);
      limitMb = sp.getInt('ds_limit') ?? 250;
      noMobileImages = sp.getBool('ds_nomobile') ?? false;
      // Encendido por defecto (dic. 2026): con datos móviles el video
      // escondido gastaba unos 170 MB al día. Clave nueva para que llegue
      // también a quien ya tenía guardado el ajuste viejo (apagado).
      lowVideoMobile = sp.getBool('ds_lowvideo2') ?? true;
      videoOnMobile = sp.getBool('ds_video_mobile') ?? false;
      mixSongs = sp.getInt('ds_mixsongs') ?? 500;
      mixArtists = sp.getInt('ds_mixartists') ?? 100;
    } catch (e) { AppLog.w('data_saver', e); }
    Directory? base;
    try {
      base = await getTemporaryDirectory();
    } catch (e) {
      _dirError = '$e';
    }
    if (base == null) {
      try {
        base = await getApplicationCacheDirectory();
      } catch (e) {
        _dirError = '$_dirError | $e';
      }
    }
    base ??= Directory.systemTemp;
    try {
      final d = Directory('${base.path}/rp_cache');
      if (!d.existsSync()) d.createSync(recursive: true);
      _dir = d;
    } catch (e) {
      _dirError = '$_dirError | crear: $e';
    }
    unawaited(prune());
  }

  Future<void> save() async {
    try {
      final sp = await Prefs.get();
      await sp.setString('ds_mode', mode.name);
      await sp.setInt('ds_limit', limitMb);
      await sp.setBool('ds_nomobile', noMobileImages);
      await sp.setBool('ds_lowvideo2', lowVideoMobile);
      await sp.setBool('ds_video_mobile', videoOnMobile);
      await sp.setInt('ds_mixsongs', mixSongs);
      await sp.setInt('ds_mixartists', mixArtists);
    } catch (e) { AppLog.w('data_saver', e); }
  }

  bool get cacheOn => mode != CacheMode.off && _dir != null;

  static String _name(String key) {
    var a = 0x811c9dc5;
    var b = 0x01000193;
    for (final c in key.codeUnits) {
      a = ((a ^ c) * 16777619) & 0xFFFFFFFF;
      b = ((b * 31) + c) & 0xFFFFFFFF;
    }
    return '${a.toRadixString(16)}${b.toRadixString(16)}';
  }

  /// ¿Hay WiFi? Pregunta a Android por la conexión activa; si no puede,
  /// busca una interfaz wlan con dirección (aproximado).
  /// Canciones que se preparan por adelantado: 3 con Wi-Fi, 1 con datos
  /// móviles (cada una es una consulta a YouTube y, si el video está
  /// bloqueado, hasta 4 búsquedas).
  static int aheadFor({required bool wifi}) => wifi ? 3 : 1;

  Future<bool> onWifi() async {
    try {
      final w = await const MethodChannel('rockplay/capture')
          .invokeMethod<bool>('onWifi');
      if (w != null) return w;
    } catch (_) {}
    try {
      final l = await NetworkInterface.list();
      return l.any((i) =>
          i.name.toLowerCase().startsWith('wlan') && i.addresses.isNotEmpty);
    } catch (err) {
      AppLog.w('data_saver', err);
      return true;
    }
  }

  /// De dónde salen las portadas que no se borran al limpiar la caché
  /// (favoritos y las más escuchadas). Lo conecta main.dart: así la caché
  /// no importa la biblioteca ni las estadísticas (antes armaban un ciclo).
  static Future<Set<String>> Function() keepSource = () async => <String>{};

  /// URLs de portadas de favoritos y de las más escuchadas.
  Future<void> refreshKeep() async {
    try {
      _keep = await keepSource();
      _keepLoaded = true;
    } catch (e) { AppLog.w('data_saver', e); }
  }

  final Map<String, Future<ImageProvider?>> _inflight = {};

  /// Imagen desde el disco; si no está, la baja (según el modo) y la guarda.
  Future<ImageProvider?> image(String url) {
    final cur = _inflight[url];
    if (cur != null) return cur;
    final f = _image(url);
    _inflight[url] = f;
    f.whenComplete(() => _inflight.remove(url)).ignore();
    return f;
  }

  Future<ImageProvider?> _image(String url) async {
    // Portada guardada en el teléfono (sacada del propio MP3).
    if (url.startsWith('/')) {
      return File(url).existsSync() ? FileImage(File(url)) : null;
    }
    await load();
    if (!cacheOn) return NetworkImage(url);
    final file = File('${_dir!.path}/${_name(url)}.img');
    try {
      if (file.existsSync() && file.lengthSync() > 0) {
        try {
          file.setLastModifiedSync(DateTime.now());
        } catch (e) { AppLog.w('data_saver', e); }
        return FileImage(file);
      }
    } catch (e) { AppLog.w('data_saver', e); }
    if (noMobileImages && !await onWifi()) return null;
    try {
      final r = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) return NetworkImage(url);
      if (mode == CacheMode.favorites) {
        if (!_keepLoaded) await refreshKeep();
        if (!_keep.contains(url)) return MemoryImage(r.bodyBytes);
      }
      await file.writeAsBytes(r.bodyBytes);
      return FileImage(file);
    } catch (err) {
      AppLog.w('data_saver', err);
      return null;
    }
  }

  /// JSON de internet, guardado unas horas para repetir menos peticiones.
  Future<dynamic> getJson(
    String url, {
    Map<String, String>? headers,
    Duration ttl = const Duration(hours: 12),
  }) async {
    await load();
    final File? f = cacheOn ? File('${_dir!.path}/${_name(url)}.json') : null;
    try {
      if (f != null &&
          await f.exists() &&
          DateTime.now().difference(await f.lastModified()) < ttl) {
        // Sin bloquear la pantalla (antes se leía de forma síncrona).
        final c = await JsonBg.decode(await f.readAsString());
        // Una respuesta de error guardada antes no sirve: se pide de nuevo.
        if (!(c is Map && c['error'] != null)) return c;
      }
    } catch (e) { AppLog.w('data_saver', e); }
    final r = await http
        .get(Uri.parse(url), headers: headers)
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    final text = utf8.decode(r.bodyBytes);
    final data = jsonDecode(text);
    // Deezer avisa «demasiadas peticiones» con código 200 y un campo
    // «error»: no se guarda y se trata como fallo para que se reintente.
    if (data is Map && data['error'] != null) {
      throw Exception('Servicio ocupado');
    }
    if (f != null) {
      try {
        f.writeAsStringSync(text);
      } catch (e) { AppLog.w('data_saver', e); }
    }
    return data;
  }

  List<File> _files() {
    final d = _dir;
    if (d == null) return <File>[];
    try {
      return d.listSync().whereType<File>().toList();
    } catch (err) {
      AppLog.w('data_saver', err);
      return <File>[];
    }
  }

  /// Para diagnóstico: estado de la carpeta del caché.
  String debugInfo() {
    final d = _dir;
    if (d == null) return 'Carpeta del caché no disponible: $_dirError';
    final m = {
      CacheMode.off: 'sin caché',
      CacheMode.unlimited: 'sin límite',
      CacheMode.limit: 'hasta ${limitMb >= 1000 ? "1 GB" : "$limitMb MB"}',
      CacheMode.favorites: 'solo favoritas',
    }[mode];
    return '${_files().length} archivos guardados · $m';
  }

  Future<int> sizeBytes() async {
    var t = 0;
    for (final f in _files()) {
      try {
        t += f.lengthSync();
      } catch (e) { AppLog.w('data_saver', e); }
    }
    return t;
  }

  Future<void> clear() async {
    for (final f in _files()) {
      try {
        f.deleteSync();
      } catch (e) { AppLog.w('data_saver', e); }
    }
  }

  /// Aplica la regla elegida: quita lo que sobre.
  Future<void> prune() async {
    await load();
    if (_dir == null) return;
    try {
      final files = _files();
      final now = DateTime.now();
      for (final f in List<File>.of(files)) {
        if (f.path.endsWith('.json') &&
            now.difference(f.lastModifiedSync()) > const Duration(days: 3)) {
          f.deleteSync();
          files.remove(f);
        }
      }
      if (mode == CacheMode.off) {
        await clear();
        return;
      }
      if (mode == CacheMode.favorites) {
        await refreshKeep();
        final keep = {for (final u in _keep) '${_name(u)}.img'};
        for (final f in files) {
          if (f.path.endsWith('.img') && !keep.contains(f.uri.pathSegments.last)) {
            f.deleteSync();
          }
        }
        return;
      }
      if (mode == CacheMode.limit) {
        final cap = limitMb * 1024 * 1024;
        var total = 0;
        for (final f in files) {
          total += f.lengthSync();
        }
        if (total > cap) {
          files.sort(
              (a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
          for (final f in files) {
            if (total <= cap * 0.9) break;
            total -= f.lengthSync();
            f.deleteSync();
          }
        }
      }
    } catch (e) { AppLog.w('data_saver', e); }
  }
}
