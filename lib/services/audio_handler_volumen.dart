part of 'audio_handler.dart';

/// Volumen: sonoridad, fundidos y volumen efectivo.
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Volumen on RockPlayAudioHandler {
  /// Ajusta el volumen según cuánto suena el video (dato de YouTube).
  void _applyLoudness(Song song, {required bool file}) {
    final id = song.videoId;
    _normFor = id;
    if (!LoudnessService.on.value || id.isEmpty || song.isRadio) {
      _normVol = 1;
      unawaited(RockPlayAudioHandler._boost.setEnabled(false).catchError((_) {}));
      _appliedVol = -1;
      _applyVol();
      return;
    }
    void apply(double db) {
      if (_normFor != id) return;
      if (file) {
        final (f, gain) = LoudnessService.fileAdjust(db);
        _normVol = f;
        unawaited(() async {
          try {
            await RockPlayAudioHandler._boost.setTargetGain(gain);
            await RockPlayAudioHandler._boost.setEnabled(gain > 0.1);
          } catch (e) { AppLog.w('audio_handler', e); }
        }());
      } else {
        _normVol = LoudnessService.embedFactor(db);
        unawaited(RockPlayAudioHandler._boost.setEnabled(false).catchError((_) {}));
      }
      _appliedVol = -1;
      _applyVol();
    }
    final c = LoudnessService.instance.cached(id);
    if (c != null) {
      apply(c);
    } else {
      _normVol = 1;
      LoudnessService.instance.loudnessDb(id).then((db) {
        if (db != null) apply(db);
      });
    }
  }

  void _applyVol() {
    var v = _sleepVol < _edgeVol ? _sleepVol : _edgeVol;
    if (_rampVol < v) v = _rampVol;
    if (_duckVol < v) v = _duckVol;
    if (recording) {
      // Grabando para «sin internet»: sin fundidos ni ajuste de volumen.
      v = _sleepVol < _duckVol ? _sleepVol : _duckVol;
    } else {
      v *= _normVol;
    }
    if (v < 0) v = 0;
    if (v > 1) v = 1;
    if ((v - _appliedVol).abs() < 0.04 && v != 1 && v != 0) return;
    if (v == _appliedVol) return;
    _appliedVol = v;
    try {
      unawaited(_player.setVolume(v));
    } catch (e) { AppLog.w('audio_handler', e); }
    unawaited(EmbedBridge.instance.setVolume((v * 100).round()));
  }

  /// Baja el volumen en los últimos segundos y lo sube al empezar la
  /// siguiente, para que el cambio no sea un corte seco.
  void _edgeFade(Duration pos, Duration? dur) {
    final outMs = FadePrefs.outMs, inMs = FadePrefs.inMs;
    var e = 1.0;
    final p = pos.inMilliseconds;
    if (_fadeIn && inMs == 0) _fadeIn = false;
    if (_fadeIn) {
      e = p / inMs;
      if (e < 0.3) e = 0.3;
      if (e >= 1) {
        e = 1;
        _fadeIn = false;
      }
    }
    final d = dur?.inMilliseconds ?? 0;
    if (d > 20000 && hasNextTrack && _s.repeat.value != 2) {
      final left = d - p;
      if (outMs > 0 && left < outMs) {
        final o = left <= 0 ? 0.3 : 0.3 + 0.7 * left / outMs;
        if (o < e) e = o;
      }
    }
    _edgeVol = e;
    _applyVol();
  }
}
