import 'dart:async';

/// Enciende el vigilante del reproductor solo cuando hace falta: mientras
/// debe sonar música o hay una llamada en curso (para retomarla al colgar).
/// Antes corría cada 4 s siempre, aunque no sonara nada.
class WatchdogSwitch {
  WatchdogSwitch(this.period, this.onTick);

  final Duration period;
  final void Function() onTick;
  Timer? _timer;

  bool get running => _timer != null;

  void sync({required bool wantPlay, required bool interrupted}) {
    final need = wantPlay || interrupted;
    if (need && _timer == null) {
      _timer = Timer.periodic(period, (_) => onTick());
    } else if (!need && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }
}
