/// Temporizador para dormir, sin Timer ni reloj propios: el reproductor
/// llama a [tick] cada segundo con la hora. Así se prueba solo.
class SleepTimer {
  DateTime? _at;
  bool endOfSong = false;

  /// Segundos finales en los que el volumen baja poco a poco.
  static const fadeSeconds = 30;

  bool get active => _at != null || endOfSong;
  DateTime? get at => _at;

  /// [d] null y [atEnd] false = apagar. Devuelve el texto a mostrar.
  String? set(Duration? d, {bool atEnd = false, required DateTime now}) {
    clear();
    if (atEnd) {
      endOfSong = true;
      return 'Al terminar la canción';
    }
    if (d == null) return null;
    _at = now.add(d);
    return format(d);
  }

  void clear() {
    _at = null;
    endOfSong = false;
  }

  /// Qué hacer en este segundo.
  SleepTick tick(DateTime now) {
    final at = _at;
    if (at == null) return const SleepTick.off();
    final left = at.difference(now);
    if (left <= Duration.zero) {
      _at = null;
      return const SleepTick.fire();
    }
    final vol = left.inSeconds < fadeSeconds
        ? left.inMilliseconds / (fadeSeconds * 1000)
        : null;
    return SleepTick(label: format(left), volume: vol);
  }

  static String format(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

class SleepTick {
  /// Texto con lo que falta (null si no cambia).
  final String? label;
  /// Volumen del fundido final (null = sin cambio).
  final double? volume;
  /// Llegó la hora: pausar.
  final bool fire;
  /// El temporizador ya no corre: cancelar el Timer.
  final bool stop;
  const SleepTick({this.label, this.volume})
      : fire = false,
        stop = false;
  const SleepTick.fire()
      : label = null,
        volume = null,
        fire = true,
        stop = true;
  const SleepTick.off()
      : label = null,
        volume = null,
        fire = false,
        stop = true;
}
