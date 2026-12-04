import 'package:flutter/services.dart';

/// Puente con Android para «grabar mientras suena» (Android 10 o más).
class Capture {
  static const MethodChannel _ch = MethodChannel('rockplay/capture');

  static Future<bool> supported() async {
    try {
      return await _ch.invokeMethod<bool>('supported') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Pide el permiso de Android y empieza a grabar en [path].
  static Future<bool> start(String path) async {
    try {
      return await _ch.invokeMethod<bool>('start', {'path': path}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Termina y devuelve los bytes guardados (≤0 si falló).
  static Future<int> stop() async {
    try {
      return await _ch.invokeMethod<int>('stop') ?? -1;
    } catch (_) {
      return -1;
    }
  }

  static Future<void> cancel() async {
    try {
      await _ch.invokeMethod<bool>('cancel');
    } catch (_) {}
  }
}
