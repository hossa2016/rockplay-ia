import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Inclinación izquierda-derecha del teléfono (-1 a 1, suavizada) para el
/// brillo del estilo Cristal. El sensor solo se lee mientras algún brillo
/// está en pantalla y la app está a la vista.
class Tilt {
  Tilt._();

  static final ValueNotifier<double> value = ValueNotifier<double>(0);
  static const _ch = EventChannel('rockplay/tilt');
  static int _users = 0;
  static StreamSubscription<dynamic>? _sub;
  static AppLifecycleListener? _life;
  static double _smooth = 0;

  static void acquire() {
    _users++;
    _sync();
  }

  static void release() {
    if (_users > 0) _users--;
    _sync();
  }

  /// Un paso del suavizado (aparte para probarlo).
  static double step(double smooth, double raw) =>
      smooth + (raw - smooth) * 0.35;

  static bool get _resumed =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
      AppLifecycleState.resumed;

  static void _sync() {
    _life ??= AppLifecycleListener(onStateChange: (_) => _sync());
    final want = _users > 0 && _resumed;
    if (want && _sub == null) {
      _sub = _ch.receiveBroadcastStream().listen((v) {
        if (v is! num) return;
        _smooth = step(_smooth, v.toDouble());
        // Solo avisa si el brillo se movería de verdad.
        if ((value.value - _smooth).abs() > 0.01) value.value = _smooth;
      }, onError: (Object _) {});
    } else if (!want && _sub != null) {
      _sub!.cancel();
      _sub = null;
    }
  }
}
