import 'package:flutter/services.dart';
import 'app_log.dart';

/// Puente con Android para «grabar mientras suena» (Android 10 o más).
class Capture {
  static const MethodChannel _ch = MethodChannel('rockplay/capture');

  static Future<bool> supported() async {
    try {
      return await _ch.invokeMethod<bool>('supported') ?? false;
    } catch (err) {
      AppLog.w('capture_service', err);
      return false;
    }
  }

  /// Pide el permiso de Android y empieza a grabar en [path].
  static Future<bool> start(String path) async {
    try {
      return await _ch.invokeMethod<bool>('start', {'path': path}) ?? false;
    } catch (err) {
      AppLog.w('capture_service', err);
      return false;
    }
  }

  /// Termina la sesión. Devuelve los bytes guardados (≤0 si falló).
  static Future<int> stop({bool keep = true}) async {
    try {
      return await _ch.invokeMethod<int>('stop', {'keep': keep}) ?? -1;
    } catch (err) {
      AppLog.w('capture_service', err);
      return -1;
    }
  }

  static Future<void> cancel() => stop(keep: false);

  /// Cierra la canción en curso (guardándola o no) y sigue grabando en
  /// [path] sin pedir permiso otra vez.
  static Future<int> rotate(String path, {required bool keep}) async {
    try {
      return await _ch.invokeMethod<int>('rotate', {'path': path, 'keep': keep}) ?? -1;
    } catch (err) {
      AppLog.w('capture_service', err);
      return -1;
    }
  }

  /// Mientras la música está en pausa no se graba nada.
  static Future<void> pause(bool on) async {
    try {
      await _ch.invokeMethod<bool>('pause', {'on': on});
    } catch (e) { AppLog.w('capture_service', e); }
  }

  static Future<bool> active() async {
    try {
      return await _ch.invokeMethod<bool>('active') ?? false;
    } catch (err) {
      AppLog.w('capture_service', err);
      return false;
    }
  }
}
