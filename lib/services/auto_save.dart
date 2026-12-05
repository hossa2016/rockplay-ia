import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/song.dart';
import '../widgets/playback_ui.dart';
import 'capture_service.dart';
import 'download_service.dart';
import 'playback_service.dart';

/// «Guardar lo que escucho»: mientras está encendido, cada canción que
/// suena completa (de principio a fin, sin adelantar) se guarda sola en
/// «Descargadas». Un solo permiso de Android por sesión.
class AutoSave {
  AutoSave._();
  static final AutoSave instance = AutoSave._();

  /// Encendido o apagado (no se recuerda al cerrar la app: Android pide
  /// permiso cada vez).
  final ValueNotifier<bool> on = ValueNotifier<bool>(false);

  /// Canciones guardadas en esta sesión (para el aviso).
  final ValueNotifier<int> savedCount = ValueNotifier<int>(0);

  final PlaybackUi _ui = PlaybackUi.instance;

  // Canción que se está grabando en el archivo actual.
  Song? _seg;
  String _segPath = '';
  bool _valid = false; // empezó en 0 y no se adelantó/retrocedió
  Duration _last = Duration.zero;
  Duration _max = Duration.zero;
  DateTime _lastAt = DateTime.now();
  bool _closed = false; // ya se cerró (terminó) y espera la siguiente
  DateTime _segAt = DateTime.now();
  bool _busy = false;

  static String _key(Song? s) => s == null ? '' : DownloadService.keyOf(s);

  /// Enciende: pide permisos y empieza. Devuelve un mensaje si no pudo.
  Future<String?> enable() async {
    if (on.value) return null;
    if (!await Capture.supported()) {
      return 'Tu Android no permite grabar el sonido de la app (se necesita Android 10 o más).';
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      return 'Android necesita el permiso de micrófono para grabar el sonido de la app.';
    }
    final path = await DownloadService.instance.newRecordingPath();
    final ok = await Capture.start(path);
    if (!ok) return 'Sin ese permiso no puedo guardar canciones.';
    _segPath = path;
    _startSegment(_ui.song.value, fresh: false);
    on.value = true;
    savedCount.value = 0;
    await PlaybackService.instance.setRecording(true);
    _ui.song.addListener(_onSong);
    _ui.position.addListener(_onPos);
    _ui.playing.addListener(_onPlaying);
    _onPlaying();
    return null;
  }

  Future<void> disable() async {
    if (!on.value) return;
    on.value = false;
    _ui.song.removeListener(_onSong);
    _ui.position.removeListener(_onPos);
    _ui.playing.removeListener(_onPlaying);
    await PlaybackService.instance.setRecording(false);
    await Capture.stop(keep: false);
    _seg = null;
  }

  /// Vuelve a empezar la canción actual desde 0 para guardarla entera.
  Future<void> restartCurrent() async {
    if (!on.value) return;
    await PlaybackService.instance.seek(Duration.zero);
    await _rotate(keep: false, next: _ui.song.value, fresh: true);
    await PlaybackService.instance.play();
  }

  bool _worth(Song? s) =>
      s != null && !s.isRadio && !DownloadService.instance.isSaved(s);

  /// [fresh]: la canción empieza ahora desde 0 (cambio de canción).
  void _startSegment(Song? s, {required bool fresh}) {
    _seg = s;
    _closed = false;
    _max = Duration.zero;
    _segAt = DateTime.now();
    _last = fresh ? Duration.zero : _ui.position.value;
    _lastAt = DateTime.now();
    // Solo sirve si arranca desde el inicio.
    _valid = _worth(s) && _last.inSeconds <= 2;
  }

  Future<void> _rotate(
      {required bool keep, required Song? next, bool fresh = true}) async {
    final song = _seg;
    final oldPath = _segPath;
    final newPath = await DownloadService.instance.newRecordingPath();
    _segPath = newPath;
    _startSegment(next, fresh: fresh);
    final bytes = await Capture.rotate(newPath, keep: keep);
    if (keep && song != null && bytes > 50000) {
      await DownloadService.instance.addRecorded(song, oldPath, bytes);
      savedCount.value++;
    }
  }

  void _onSong() {
    if (!on.value || _busy) return;
    final s = _ui.song.value;
    if (_key(s) == _key(_seg)) return;
    _busy = true;
    // Cambió de canción: la anterior se guarda solo si sonó completa.
    final keep = !_closed && _valid && _complete();
    _rotate(keep: keep, next: s).whenComplete(() {
      _busy = false;
      // Por si cambió otra vez mientras se cerraba el archivo.
      if (_key(_ui.song.value) != _key(_seg)) _onSong();
    });
  }

  bool _complete() {
    final d = _ui.duration.value;
    if (d == null || d.inSeconds < 20) return false;
    return _max >= d - const Duration(seconds: 3);
  }

  void _onPos() {
    if (!on.value || _seg == null) return;
    final p = _ui.position.value;
    final now = DateTime.now();
    if (_key(_ui.song.value) != _key(_seg)) return;
    final age = now.difference(_segAt);
    if (age < const Duration(milliseconds: 1500)) {
      // Los primeros instantes la posición puede ser la de la canción
      // anterior: no se usa.
      _last = p;
      _lastAt = now;
      return;
    }
    if (age < const Duration(seconds: 6) && p.inSeconds > 6) {
      _valid = false; // empezó a mitad de canción
    }
    if (_ui.playing.value) {
      final expected = _last + now.difference(_lastAt);
      // Un salto de más de 4 s (adelantar o retroceder) deja el archivo
      // incompleto o repetido: esta canción ya no se guarda.
      if ((p - expected).inMilliseconds.abs() > 4000 && p.inSeconds > 2) {
        _valid = false;
      }
    }
    _last = p;
    _lastAt = now;
    if (p > _max) _max = p;
    // Llegó al final (y quizás no hay otra canción después).
    final d = _ui.duration.value;
    if (!_closed &&
        !_busy &&
        d != null &&
        d.inSeconds >= 20 &&
        p >= d - const Duration(milliseconds: 1200)) {
      _closed = true;
      if (_valid) {
        _busy = true;
        final song = _seg;
        _rotate(keep: true, next: null).whenComplete(() {
          _busy = false;
          _closed = true;
          _seg = song; // sigue siendo la misma hasta que cambie
          if (_key(_ui.song.value) != _key(_seg)) _onSong();
        });
      }
    }
  }

  void _onPlaying() {
    if (!on.value) return;
    // En pausa no se graba (así la pausa no queda en el archivo).
    Capture.pause(!_ui.playing.value);
    _lastAt = DateTime.now();
    _last = _ui.position.value;
  }
}
