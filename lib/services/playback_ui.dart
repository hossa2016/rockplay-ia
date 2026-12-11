
import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'playback_service.dart';

/// Espejo del estado de reproducción para la interfaz.
///
/// Escucha UNA sola vez los streams de [PlaybackService] y guarda el último
/// valor en [ValueNotifier]s, así cualquier pantalla (mini-reproductor,
/// pantalla completa, listas) muestra el estado correcto aunque se cree tarde.
///
/// Solo guarda estado: el widget de la pantalla del celular está en
/// [HomeWidgetSync] y el historial de escuchas en [PlayHistory] (antes todo
/// vivía aquí, en widgets/, haciendo red y escribiendo historial).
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

  void bumpLibrary() => libraryRevision.value = libraryRevision.value + 1;

  void start() {
    if (_started) return;
    _started = true;
    final p = PlaybackService.instance;
    p.currentSong.listen((s) => song.value = s, onError: (Object _) {});
    p.playing.listen((v) => playing.value = v, onError: (Object _) {});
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
}
