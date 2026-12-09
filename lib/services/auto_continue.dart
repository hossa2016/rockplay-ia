import 'package:flutter/foundation.dart';
import 'prefs.dart';
import 'app_log.dart';

/// «Seguir con música parecida»: al acabar la cola, la música no se
/// detiene; se agregan canciones parecidas al último artista.
class AutoContinue {
  static const String _key = 'auto_continue_v1';
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await Prefs.get();
      on.value = p.getBool(_key) ?? true;
    } catch (e) { AppLog.w('auto_continue', e); }
  }

  static Future<void> set(bool v) async {
    on.value = v;
    try {
      final p = await Prefs.get();
      await p.setBool(_key, v);
    } catch (e) { AppLog.w('auto_continue', e); }
  }
}

/// Paso entre canciones: 0 = corte directo, 1 = suave (2,5 s),
/// 2 = largo (6 s de bajada y 3 s de subida).
class FadePrefs {
  static const String _key = 'fade_mode_v1';
  static final ValueNotifier<int> mode = ValueNotifier<int>(1);
  static bool _loaded = false;
  static const List<String> labels = ['Sin transición', 'Suave', 'Larga'];

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await Prefs.get();
      mode.value = (p.getInt(_key) ?? 1).clamp(0, 2);
    } catch (e) { AppLog.w('auto_continue', e); }
  }

  static Future<void> set(int v) async {
    mode.value = v.clamp(0, 2);
    try {
      final p = await Prefs.get();
      await p.setInt(_key, mode.value);
    } catch (e) { AppLog.w('auto_continue', e); }
  }

  static int get outMs => const [0, 2500, 6000][mode.value];
  static int get inMs => const [0, 1500, 3000][mode.value];
}
