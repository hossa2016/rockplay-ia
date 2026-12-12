import 'package:flutter/foundation.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Ayudas de la app: guía de bienvenida, explicaciones en Ajustes y consejos.
class HelpSettings {
  // Explicaciones de Ajustes apagadas por defecto (la guía ya explica lo
  // básico); se encienden en Ajustes → Ayuda.
  static final ValueNotifier<bool> showTips = ValueNotifier<bool>(false);
  static const List<String> tipIds = ['buscar_resultados'];
  /// Consejos que se muestran una sola vez, con o sin ayudas encendidas.
  static const Set<String> onceTips = {'buscar_resultados'};

  /// Modo para desarrolladores: muestra el registro de errores en Ajustes.
  /// Se activa tocando 7 veces la versión, al final de Ajustes.
  static final ValueNotifier<bool> devMode = ValueNotifier<bool>(false);

  static Future<void> load() async {
    try {
      final p = await Prefs.get();
      showTips.value = p.getBool('help_tips') ?? false;
      devMode.value = p.getBool('help_dev') ?? false;
    } catch (e) { AppLog.w('help_settings', e); }
  }

  static Future<void> setDevMode(bool v) async {
    devMode.value = v;
    try {
      final p = await Prefs.get();
      await p.setBool('help_dev', v);
    } catch (e) { AppLog.w('help_settings', e); }
  }

  static Future<void> setShowTips(bool v) async {
    showTips.value = v;
    try {
      final p = await Prefs.get();
      await p.setBool('help_tips', v);
    } catch (e) { AppLog.w('help_settings', e); }
  }

  static Future<bool> onboardingSeen() async {
    try {
      final p = await Prefs.get();
      return p.getBool('help_onboarding') ?? false;
    } catch (err) {
      AppLog.w('help_settings', err);
      return true;
    }
  }

  static Future<void> markOnboarding(bool seen) async {
    try {
      final p = await Prefs.get();
      await p.setBool('help_onboarding', seen);
    } catch (e) { AppLog.w('help_settings', e); }
  }

  static Future<bool> tipSeen(String id) async {
    try {
      final p = await Prefs.get();
      return p.getBool('help_tip_$id') ?? false;
    } catch (err) {
      AppLog.w('help_settings', err);
      return true;
    }
  }

  static Future<void> markTip(String id, bool seen) async {
    try {
      final p = await Prefs.get();
      await p.setBool('help_tip_$id', seen);
    } catch (e) { AppLog.w('help_settings', e); }
  }

  /// Vuelve a mostrar los consejos de cada pantalla.
  static Future<void> resetTips() async {
    for (final id in tipIds) {
      await markTip(id, false);
    }
  }
}
