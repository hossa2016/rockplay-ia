import 'package:flutter/foundation.dart';

import 'prefs.dart';
import 'app_log.dart';

/// La animación de entrada se ve la primera vez de cada día (no en cada
/// arranque) y se puede apagar.
class IntroDay {
  static bool seenToday = false;
  /// Ajustes › Estilo › «Animación de inicio».
  static bool enabled = true;
  static const _key = 'intro_day_v1';
  static const _onKey = 'intro_enabled_v1';

  /// La app se abrió desde el widget, un atajo o una alarma: sin intro.
  static final ValueNotifier<int> skipRequest = ValueNotifier<int>(0);
  static void skip() => skipRequest.value++;

  static Future<void> setEnabled(bool v) async {
    enabled = v;
    try {
      final sp = await Prefs.get();
      await sp.setBool(_onKey, v);
    } catch (e) { AppLog.w('intro_day', e); }
  }
  static String get _today {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  static Future<void> load() async {
    try {
      final sp = await Prefs.get();
      seenToday = sp.getString(_key) == _today;
      enabled = sp.getBool(_onKey) ?? true;
    } catch (e) { AppLog.w('intro_day', e); }
  }

  static Future<void> mark() async {
    try {
      final sp = await Prefs.get();
      await sp.setString(_key, _today);
    } catch (e) { AppLog.w('intro_day', e); }
  }
}
