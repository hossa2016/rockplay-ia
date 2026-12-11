/// Qué hacer cuando el video no avanza (revisado cada ~4 s).
enum StallAction {
  /// Todo bien o nada que vigilar.
  none,
  /// ~8 s quieto: pedir el sonido (si Android no lo da, es una llamada).
  askFocus,
  /// ~16 s y ~24 s: recargar el video donde iba.
  reload,
  /// ~32 s: fuera de la app no se salta; con la app abierta, a la siguiente.
  skip,
}

/// Vigilante de atascos: cuenta revisiones seguidas sin avance y decide.
/// No sabe de videos ni de Android; el reproductor ejecuta la acción.
class StallWatchdog {
  Duration _lastPos = Duration.zero;
  int stuck = 0;
  bool awayLogged = false;

  void reset() => stuck = 0;

  /// [watching]: el usuario quiere que suene un video (no radio ni carga).
  /// [away]: la app está en segundo plano y el video dice estar activo.
  StallAction check({
    required bool watching,
    required Duration pos,
    required bool playing,
    required bool away,
  }) {
    if (!watching) {
      stuck = 0;
      return StallAction.none;
    }
    final moving = (pos - _lastPos).inMilliseconds.abs() > 500;
    _lastPos = pos;
    if (playing && moving) {
      stuck = 0;
      return StallAction.none;
    }
    if (away) {
      // Fuera de la app la posición se actualiza lento: no tocar.
      stuck = 0;
      return StallAction.none;
    }
    awayLogged = false;
    stuck++;
    if (stuck == 2) return StallAction.askFocus;
    if (stuck == 4 || stuck == 6) return StallAction.reload;
    if (stuck >= 8) {
      stuck = 0;
      return StallAction.skip;
    }
    return StallAction.none;
  }
}
