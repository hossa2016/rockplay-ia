import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      final p = await SharedPreferences.getInstance();
      on.value = p.getBool(_key) ?? true;
    } catch (_) {}
  }

  static Future<void> set(bool v) async {
    on.value = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_key, v);
    } catch (_) {}
  }
}
