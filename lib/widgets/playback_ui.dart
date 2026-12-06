
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../models/song.dart';
import '../services/library_service.dart';
import '../services/playback_service.dart';
import '../services/stats_service.dart';
import '../services/music_mode.dart';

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
      _logHistory(s);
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
    } catch (_) {}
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
    } catch (_) {}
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
    } catch (_) {}
  }
}
