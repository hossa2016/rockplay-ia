import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show FileImage, MemoryImage, NetworkImage;
import '../services/data_saver.dart';
import 'dart:io';

import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import '../services/library_service.dart';
import '../services/playback_service.dart';
import '../services/stats_service.dart';
import '../services/music_mode.dart';
import 'cover_art.dart';
import '../services/app_log.dart';

/// Espejo del estado de reproducción para la interfaz.
///
/// Escucha UNA sola vez los streams de [PlaybackService] y guarda el último
/// valor en [ValueNotifier]s, así cualquier pantalla (mini-reproductor,
/// pantalla completa, listas) muestra el estado correcto aunque se cree tarde.
class PlaybackUi {
  PlaybackUi._();
  static final PlaybackUi instance = PlaybackUi._();

  final ValueNotifier<Song?> song = ValueNotifier<Song?>(null);
  final ValueNotifier<bool> playing = ValueNotifier<bool>(false);
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);
  final ValueNotifier<String?> error = ValueNotifier<String?>(null);
  /// «Cargando…» y similares: se muestran en gris, no como error.
  final ValueNotifier<String?> status = ValueNotifier<String?>(null);
  /// Video de la canción que falló (el aviso puede llegar ya en la siguiente).
  final ValueNotifier<String?> errorVideo = ValueNotifier<String?>(null);
  final ValueNotifier<Duration> position = ValueNotifier<Duration>(Duration.zero);
  final ValueNotifier<Duration?> duration = ValueNotifier<Duration?>(null);
  final ValueNotifier<List<Song>> queue = ValueNotifier<List<Song>>(const <Song>[]);
  final ValueNotifier<int?> index = ValueNotifier<int?>(null);
  final ValueNotifier<int> repeat = ValueNotifier<int>(0);
  final ValueNotifier<String?> sleepLabel = ValueNotifier<String?>(null);

  /// Sube cada vez que cambian favoritos o historial.
  final ValueNotifier<int> libraryRevision = ValueNotifier<int>(0);

  bool _started = false;
  String _lastLogged = '';

  void bumpLibrary() => libraryRevision.value = libraryRevision.value + 1;

  void start() {
    if (_started) return;
    _started = true;
    final p = PlaybackService.instance;

    p.currentSong.listen((s) {
      song.value = s;
      _logLater(s);
      _updateWidget(s);
    }, onError: (Object _) {});
    p.playing.listen((v) {
      playing.value = v;
      _widgetPlaying(v);
    }, onError: (Object _) {});
    // Al cambiar de modo, el widget dice el nombre nuevo.
    MusicModeService.mode.addListener(() {
      _wPlaying = null;
      _widgetPlaying(playing.value);
    });
    p.loading.listen((v) => loading.value = v, onError: (Object _) {});
    p.error.listen((v) => error.value = v, onError: (Object _) {});
    p.status.listen((v) => status.value = v, onError: (Object _) {});
    p.errorVideo.listen((v) => errorVideo.value = v, onError: (Object _) {});
    p.position.listen((v) => position.value = v, onError: (Object _) {});
    p.duration.listen((v) => duration.value = v, onError: (Object _) {});
    p.queue.listen((v) => queue.value = v, onError: (Object _) {});
    p.currentIndex.listen((v) => index.value = v, onError: (Object _) {});
    p.repeat.listen((v) => repeat.value = v, onError: (Object _) {});
    p.sleepLabel.listen((v) => sleepLabel.value = v, onError: (Object _) {});
  }

  String _widgetKey = '';
  bool? _wPlaying;

  /// El widget muestra pausa mientras suena y play si está en pausa.
  Future<void> _widgetPlaying(bool v) async {
    if (_wPlaying == v) return;
    _wPlaying = v;
    try {
      await HomeWidget.saveWidgetData<bool>('np_playing', v);
      await HomeWidget.saveWidgetData<String>(
          'np_brand', MusicModeService.appName);
      await HomeWidget.updateWidget(androidName: 'NowPlayingWidget');
    } catch (e) { AppLog.w('playback_ui', e); }
  }

  /// Widget de pantalla de inicio «Seguir escuchando».
  Future<void> _updateWidget(Song? s) async {
    if (s == null) return;
    final k = '${s.title}|${s.artist}';
    if (k == _widgetKey) return;
    _widgetKey = k;
    try {
      await HomeWidget.saveWidgetData<String>('np_title', s.title);
      await HomeWidget.saveWidgetData<String>(
          'np_artist', s.isRadio ? 'Radio en vivo' : s.artist);
      await HomeWidget.updateWidget(androidName: 'NowPlayingWidget');
    } catch (e) { AppLog.w('playback_ui', e); }
    unawaited(_widgetCover(s, k));
  }

  /// Portada pequeña en el widget: la del MP3 o una copia de la de internet.
  Future<void> _widgetCover(Song s, String k) async {
    try {
      var url = s.isRadio ? s.image : await SongArtwork.of(s);
      if (k != _widgetKey) return;
      var path = '';
      if (url.startsWith('/')) {
        path = url;
      } else if (url.startsWith('http')) {
        // La carátula pasa por el ahorro de datos: se usa lo que ya bajó
        // (sin pedirla dos veces) y con datos móviles se respeta «sin
        // imágenes».
        final ds = DataSaver.instance;
        final p = await ds.image(url);
        List<int>? bytes;
        if (p is FileImage) {
          path = p.file.path;
        } else if (p is MemoryImage) {
          bytes = p.bytes;
        } else if (p is NetworkImage &&
            (!ds.noMobileImages || await ds.onWifi())) {
          final r =
              await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
          if (r.statusCode == 200) bytes = r.bodyBytes;
        }
        if (bytes != null && bytes.length > 500) {
          final dir = await getApplicationDocumentsDirectory();
          final f = File('${dir.path}/widget_cover.jpg');
          await f.writeAsBytes(bytes, flush: true);
          path = f.path;
        }
      }
      if (k != _widgetKey) return;
      await HomeWidget.saveWidgetData<String>('np_cover', path);
      await HomeWidget.updateWidget(androidName: 'NowPlayingWidget');
    } catch (e) { AppLog.w('playback_ui', e); }
  }

  Timer? _logTimer;
  String _pendingKey = '';

  /// Cuenta como escuchada solo si suena 30 segundos (antes contaba aunque
  /// la saltaras al segundo y se inflaban tus números).
  void _logLater(Song? s) {
    if (s == null || s.isRadio) return;
    final k = LibraryService.keyOf(s);
    if (k.isEmpty || k == _pendingKey || k == _lastLogged) return;
    _pendingKey = k;
    _logTimer?.cancel();
    _logTimer = Timer(const Duration(seconds: 30), () {
      final cur = song.value;
      if (cur != null && LibraryService.keyOf(cur) == k) _logHistory(cur);
      _pendingKey = '';
    });
  }

  Future<void> _logHistory(Song? s) async {
    // Tus MP3 también van al historial y a tus números (antes se saltaban).
    if (s == null || s.isRadio) return;
    final k = LibraryService.keyOf(s);
    if (k.isEmpty || k == _lastLogged) return;
    _lastLogged = k;
    try {
      await LibraryService.instance.addToHistory(s);
      await StatsService.instance.record(s);
      bumpLibrary();
    } catch (e) { AppLog.w('playback_ui', e); }
  }
}
