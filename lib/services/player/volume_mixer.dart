/// Volumen final del reproductor: combina el temporizador, los fundidos,
/// el despertador, el locutor y «Volumen parejo». Sin audio: se prueba solo.
class VolumeMixer {
  double sleep = 1, edge = 1, ramp = 1, duck = 1, norm = 1;
  bool recording = false;
  double applied = 1;
  bool fadeIn = false;

  /// Obliga a aplicar el próximo valor aunque sea igual.
  void invalidate() => applied = -1;

  double get target {
    double v;
    if (recording) {
      // Grabando para «sin internet»: sin fundidos ni ajuste de volumen.
      v = sleep < duck ? sleep : duck;
    } else {
      v = [sleep, edge, ramp, duck].reduce((a, b) => a < b ? a : b) * norm;
    }
    return v.clamp(0.0, 1.0);
  }

  /// El volumen a poner ahora, o null si no vale la pena cambiarlo.
  double? next() {
    final v = target;
    if ((v - applied).abs() < 0.04 && v != 1 && v != 0) return null;
    if (v == applied) return null;
    applied = v;
    return v;
  }

  /// Fundido de entrada y de salida entre canciones. [canFadeOut]: hay
  /// siguiente canción y no se repite la actual.
  void edgeFade(Duration pos, Duration? dur,
      {required int inMs, required int outMs, required bool canFadeOut}) {
    var e = 1.0;
    final p = pos.inMilliseconds;
    if (fadeIn && inMs == 0) fadeIn = false;
    if (fadeIn) {
      e = p / inMs;
      if (e < 0.3) e = 0.3;
      if (e >= 1) {
        e = 1;
        fadeIn = false;
      }
    }
    final d = dur?.inMilliseconds ?? 0;
    if (d > 20000 && canFadeOut) {
      final left = d - p;
      if (outMs > 0 && left < outMs) {
        final o = left <= 0 ? 0.3 : 0.3 + 0.7 * left / outMs;
        if (o < e) e = o;
      }
    }
    edge = e;
  }
}
