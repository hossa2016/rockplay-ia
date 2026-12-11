part of 'audio_handler.dart';

/// Volumen: sonoridad, fundidos y volumen efectivo.
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Volumen on RockPlayAudioHandler {
  /// Ajusta el volumen según cuánto suena el video (dato de YouTube).
  void _applyLoudness(Song song, {required bool file}) {
    final id = song.videoId;
    _normFor = id;
    if (!LoudnessService.on.value || id.isEmpty || song.isRadio) {
      _vol.norm = 1;
      unawaited(RockPlayAudioHandler._boost.setEnabled(false).catchError((_) {}));
      _vol.invalidate();
      _applyVol();
      return;
    }
    void apply(double db) {
      if (_normFor != id) return;
      if (file) {
        final (f, gain) = LoudnessService.fileAdjust(db);
        _vol.norm = f;
        unawaited(() async {
          try {
            await RockPlayAudioHandler._boost.setTargetGain(gain);
            await RockPlayAudioHandler._boost.setEnabled(gain > 0.1);
          } catch (e) { AppLog.w('audio_handler', e); }
        }());
      } else {
        _vol.norm = LoudnessService.embedFactor(db);
        unawaited(RockPlayAudioHandler._boost.setEnabled(false).catchError((_) {}));
      }
      _vol.invalidate();
      _applyVol();
    }
    final c = LoudnessService.instance.cached(id);
    if (c != null) {
      apply(c);
    } else {
      _vol.norm = 1;
      LoudnessService.instance.loudnessDb(id).then((db) {
        if (db != null) apply(db);
      });
    }
  }

  void _applyVol() {
    final v = _vol.next();
    if (v == null) return;
    try {
      unawaited(_player.setVolume(v));
    } catch (e) { AppLog.w('audio_handler', e); }
    unawaited(EmbedBridge.instance.setVolume((v * 100).round()));
  }

  /// Baja el volumen en los últimos segundos y lo sube al empezar la
  /// siguiente, para que el cambio no sea un corte seco.
  void _edgeFade(Duration pos, Duration? dur) {
    _vol.edgeFade(pos, dur,
        inMs: FadePrefs.inMs,
        outMs: FadePrefs.outMs,
        canFadeOut: hasNextTrack && _s.repeat.value != 2);
    _applyVol();
  }
}
