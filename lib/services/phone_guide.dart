import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_log.dart';
import 'prefs.dart';

/// Guía «Si la música se corta»: los Xiaomi (MIUI/HyperOS) cierran las apps
/// en segundo plano si no tienen «Inicio automático». Abre las pantallas
/// del sistema; nunca cambia nada solo.
class PhoneGuide {
  PhoneGuide._();

  static const MethodChannel _ch = MethodChannel('rockplay/capture');
  static const String _shownKey = 'xiaomi_guide_shown';

  /// Marcas con el sistema de Xiaomi.
  static bool isXiaomiMaker(String maker) {
    final m = maker.toLowerCase();
    return m.contains('xiaomi') || m.contains('redmi') || m.contains('poco');
  }

  static Future<bool> isXiaomi() async {
    try {
      return isXiaomiMaker(await _ch.invokeMethod<String>('maker') ?? '');
    } catch (e) {
      AppLog.w('phone_guide', e);
      return false;
    }
  }

  /// ¿Mostrar el aviso de Inicio? Solo en Xiaomi y una sola vez.
  static Future<bool> shouldNotice() async {
    try {
      final sp = await Prefs.get();
      if (sp.getBool(_shownKey) == true) return false;
      return await isXiaomi();
    } catch (e) {
      AppLog.w('phone_guide', e);
      return false;
    }
  }

  static Future<void> noticeSeen() async {
    try {
      await (await Prefs.get()).setBool(_shownKey, true);
    } catch (e) {
      AppLog.w('phone_guide', e);
    }
  }

  /// Pantalla de «Inicio automático» de Xiaomi; si no existe, los ajustes
  /// de la app.
  static Future<void> openAutostart() async {
    try {
      await const AndroidIntent(
        componentName:
            'com.miui.permcenter.autostart.AutoStartManagementActivity',
        package: 'com.miui.securitycenter',
      ).launch();
    } catch (e) {
      AppLog.w('phone_guide', e);
      await openAppSettings();
    }
  }

  /// Ajustes de la app (Batería › Sin restricciones).
  static Future<void> openBattery() async {
    try {
      await openAppSettings();
    } catch (e) {
      AppLog.w('phone_guide', e);
    }
  }
}
