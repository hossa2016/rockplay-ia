import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'embed_bridge.dart';
import 'playback_service.dart';

/// Lo que se configuró en el ensayo sigue vivo al cerrar la hoja: bucle
/// A–B, velocidad y tono se mantienen hasta que cambia la canción.
class RehearsalSession {
  RehearsalSession._();
  static final RehearsalSession instance = RehearsalSession._();

  String key = '';
  Duration? a, b;
  bool _loop = false;
  double speed = 1, semi = 0;
  int bpm = 100;
  Duration pos = Duration.zero;
  StreamSubscription<Duration>? _posSub;
  // Vive lo que vive la app (servicio único): no se cancela.
  // ignore: cancel_subscriptions
  StreamSubscription<Song?>? _songSub;

  /// Avisa al reproductor para mostrar o quitar el indicador de ensayo.
  final ValueNotifier<int> changed = ValueNotifier<int>(0);
  void notify() => changed.value++;

  bool get loop => _loop;
  set loop(bool v) {
    _loop = v;
    EmbedBridge.instance.keepFast = v;
    _listen();
    notify();
  }

  /// Quita bucle, velocidad y tono (desde el indicador del reproductor).
  void stopAll() {
    final k = key;
    _reset(k);
    _listen();
  }

  bool get active => _loop || speed != 1 || semi != 0;

  void open(Song s) {
    final k = '${s.artist}|${s.title}'.toLowerCase();
    if (k != key) _reset(k);
    _listen();
  }

  void _reset(String k) {
    key = k;
    a = b = null;
    _loop = false;
    EmbedBridge.instance.keepFast = false;
    bpm = 100; // se vuelve a leer para la canción nueva
    notify();
    if (speed != 1 || semi != 0) {
      speed = 1;
      semi = 0;
      PlaybackService.instance.setRate(1, 1);
    }
  }

  /// Escucha la posición solo mientras la hoja está abierta o hay bucle
  /// (no gasta batería en reposo).
  bool sheetOpen = false;
  void _listen() {
    final need = sheetOpen || _loop;
    if (need && _posSub == null) {
      _posSub = PlaybackService.instance.position.listen((p) {
        pos = p;
        final x = a, y = b;
        if (_loop && x != null && y != null && y > x && p >= y) {
          PlaybackService.instance.seek(x);
        }
      });
    } else if (!need) {
      _posSub?.cancel();
      _posSub = null;
    }
    // Al cambiar de canción se apaga todo.
    _songSub ??= PlaybackService.instance.currentSong.listen((s) {
      if (s == null) return;
      final k = '${s.artist}|${s.title}'.toLowerCase();
      if (key.isNotEmpty && k != key) {
        _reset(k);
        _listen();
        onSongChanged?.call();
      }
    });
  }

  /// La hoja abierta se cierra si cambia la canción (sus datos ya no
  /// corresponden).
  VoidCallback? onSongChanged;

  void close() {
    sheetOpen = false;
    onSongChanged = null;
    _listen();
  }
}
