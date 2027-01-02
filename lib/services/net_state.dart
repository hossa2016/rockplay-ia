import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';

/// ¿Hay internet? Android avisa cuando la red se va o vuelve (canal nativo
/// «rockplay/net»); si ese aviso no llega, [check] pregunta con una
/// búsqueda de DNS corta. El reproductor lo usa para esperar en vez de
/// saltar canciones sin red, y para reintentar cuando vuelve.
class NetState {
  NetState._();

  static final ValueNotifier<bool> online = ValueNotifier<bool>(true);
  static const _ch = EventChannel('rockplay/net');
  static StreamSubscription<dynamic>? _sub;

  static void start() {
    _sub ??= _ch.receiveBroadcastStream().listen((v) {
      if (v is bool) set(v);
    }, onError: (Object e) => AppLog.w('net_state', e));
  }

  /// Deja de escuchar (pruebas o cierre).
  static Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }

  /// Cambia el estado (y lo anota cuando cambia).
  static void set(bool v) {
    if (online.value == v) return;
    online.value = v;
    AppLog.i('red', v ? 'Volvió la red' : 'Sin red');
  }

  /// Pregunta de verdad si hay internet (3 s como máximo).
  static Future<bool> check() async {
    try {
      final r = await InternetAddress.lookup('www.youtube.com')
          .timeout(const Duration(seconds: 3));
      final ok = r.isNotEmpty && r.first.rawAddress.isNotEmpty;
      set(ok);
      return ok;
    } catch (_) {
      set(false);
      return false;
    }
  }

  /// true si el error parece de red (sin conexión, tiempo agotado, DNS).
  static bool isNetError(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is HttpException ||
      e.toString().contains('Failed host lookup') ||
      e.toString().contains('Connection closed');
}
