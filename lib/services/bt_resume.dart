import 'package:flutter/foundation.dart';

import 'app_log.dart';
import 'prefs.dart';

/// «Seguir al volver el audífono»: si la música se pausó porque el
/// audífono Bluetooth se desconectó (o se quedó sin batería) y el mismo
/// vuelve en menos de 5 minutos, sigue sonando sola.
class BtResume {
  BtResume._();

  static const String _key = 'bt_resume_v1';
  static const Duration window = Duration(minutes: 5);
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);

  static Future<void> load() async {
    try {
      final p = await Prefs.get();
      on.value = p.getBool(_key) ?? true;
    } catch (e) {
      AppLog.w('bt_resume', e);
    }
  }

  static Future<void> set(bool v) async {
    on.value = v;
    try {
      final p = await Prefs.get();
      await p.setBool(_key, v);
    } catch (e) {
      AppLog.w('bt_resume', e);
    }
  }

  /// Tipo de salida Bluetooth (clásico o LE) por el nombre del tipo.
  static bool isBt(String typeName) =>
      RegExp(r'bluetooth|ble', caseSensitive: false).hasMatch(typeName);
}

/// Reglas puras (con pruebas): qué audífono se fue y si el que volvió es
/// el mismo a tiempo.
class BtResumeLogic {
  String? _device;
  DateTime? _at;

  String? get waitingFor => _device;

  /// La pausa vino de que se desconectó [device] (null: no era Bluetooth).
  void noisy(String? device, DateTime now) {
    _device = (device == null || device.trim().isEmpty) ? null : device.trim();
    _at = _device == null ? null : now;
  }

  /// Cualquier otra pausa o una reproducción nueva cancela la espera.
  void clear() {
    _device = null;
    _at = null;
  }

  /// true si [added] es el audífono que se fue y volvió a tiempo (y se
  /// olvida, para no reanudar dos veces).
  bool back(String added, DateTime now) {
    final d = _device, at = _at;
    if (d == null || at == null) return false;
    if (now.difference(at) > BtResume.window) {
      clear();
      return false;
    }
    if (added.trim() != d) return false;
    clear();
    return true;
  }
}
