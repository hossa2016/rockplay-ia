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
  /// Fuera de la app, ~60 s y ~120 s sin avanzar: comprobar que no sea una
  /// llamada y recargar el video donde iba (nunca saltar).
  awayReload,
}

/// Vigilante de atascos: cuenta revisiones seguidas sin avance y decide.
/// No sabe de videos ni de Android; el reproductor ejecuta la acción.
class StallWatchdog {
  Duration _lastPos = Duration.zero;
  int stuck = 0;
  int awayStuck = 0;
  bool awayLogged = false;

  void reset() {
    stuck = 0;
    awayStuck = 0;
  }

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
      awayStuck = 0;
      return StallAction.none;
    }
    final moving = (pos - _lastPos).inMilliseconds.abs() > 500;
    _lastPos = pos;
    if (moving) awayStuck = 0;
    if (playing && moving) {
      stuck = 0;
      return StallAction.none;
    }
    if (away) {
      // Fuera de la app la posición se actualiza lento (cada ~2 s): se
      // espera mucho más, pero ya no para siempre. Antes, si el 4G se caía
      // con la pantalla apagada, el video se quedaba cargando sin fin.
      stuck = 0;
      awayStuck++;
      if (awayStuck == 15 || awayStuck == 30) return StallAction.awayReload;
      if (awayStuck >= 45) {
        // Después, otra recarga cada ~1 min mientras siga quieto.
        awayStuck = 30;
        return StallAction.awayReload;
      }
      return StallAction.none;
    }
    awayStuck = 0;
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
