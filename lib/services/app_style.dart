import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'prefs.dart';

/// Apariencia de la app. Se combina con el modo de música (rock o Pulso):
/// cada estilo tiene su versión para cada modo.
enum AppStyle { clasico, amplificador, minimal, cristal }

class AppStyleService {
  AppStyleService._();
  static const _key = 'app_style';

  static final ValueNotifier<AppStyle> style = ValueNotifier(AppStyle.clasico);

  static bool get amp => style.value == AppStyle.amplificador;
  static bool get minimal => style.value == AppStyle.minimal;
  static bool get cristal => style.value == AppStyle.cristal;

  static String label(AppStyle s) => switch (s) {
        AppStyle.clasico => 'Clásico',
        AppStyle.amplificador => 'Amplificador',
        AppStyle.minimal => 'Minimal',
        AppStyle.cristal => 'Cristal',
      };

  static String describe(AppStyle s) => switch (s) {
        AppStyle.clasico => 'El de siempre: negro, rojo y ámbar',
        AppStyle.amplificador =>
          'Como un equipo de sonido: dorado, naranja, casete y tocadiscos',
        AppStyle.minimal => 'Limpio y tranquilo: casi todo negro y blanco',
        AppStyle.cristal =>
          'Vidrio sobre color en movimiento: barra de pestañas, mini reproductor y controles de cristal',
      };

  /// Cristal: «Reducir transparencia» (vidrio sin desenfoque, más
  /// contraste y fondo quieto). Lo elige el usuario.
  static final ValueNotifier<bool> reduceGlass = ValueNotifier(false);
  static const _reduceKey = 'reduce_glass_v1';

  /// Teléfono de gama baja (poca RAM): el vidrio va sin desenfoque aunque
  /// no se haya pedido.
  static bool lowEnd = false;

  /// Ahorro de batería: el del sistema (automático) o el de la app (manual).
  /// Apaga el fondo animado, el desenfoque y las animaciones decorativas,
  /// y espacia las consultas al reproductor.
  static final ValueNotifier<bool> saverManual = ValueNotifier(false);
  static final ValueNotifier<bool> systemSaver = ValueNotifier(false);
  static final ValueNotifier<bool> batterySaver = ValueNotifier(false);
  static const _saverKey = 'battery_saver_v1';

  static void _syncSaver() =>
      batterySaver.value = saverManual.value || systemSaver.value;

  static Future<void> setSaver(bool v) async {
    saverManual.value = v;
    _syncSaver();
    try {
      final sp = await Prefs.get();
      await sp.setBool(_saverKey, v);
    } catch (_) {}
  }

  /// Lee el ahorro de batería del sistema (al abrir y al volver a la app).
  static Future<void> refreshSystemSaver() async {
    try {
      systemSaver.value = await const MethodChannel('rockplay/capture')
              .invokeMethod<bool>('powerSave') ??
          false;
    } catch (_) {}
    _syncSaver();
  }

  /// El vidrio usa desenfoque real (caro) solo si nada lo impide.
  static bool get realBlur =>
      !reduceGlass.value && !lowEnd && !batterySaver.value;

  static Future<void> load() async {
    try {
      final sp = await Prefs.get();
      final v = sp.getString(_key);
      style.value = AppStyle.values.firstWhere((s) => s.name == v,
          orElse: () => AppStyle.clasico);
      reduceGlass.value = sp.getBool(_reduceKey) ?? false;
      saverManual.value = sp.getBool(_saverKey) ?? false;
    } catch (_) {}
    await refreshSystemSaver();
    try {
      lowEnd = await const MethodChannel('rockplay/capture')
              .invokeMethod<bool>('lowEnd') ??
          false;
    } catch (_) {}
  }

  static Future<void> setReduceGlass(bool v) async {
    reduceGlass.value = v;
    try {
      final sp = await Prefs.get();
      await sp.setBool(_reduceKey, v);
    } catch (_) {}
  }

  static Future<void> set(AppStyle s) async {
    style.value = s;
    try {
      final sp = await Prefs.get();
      await sp.setString(_key, s.name);
    } catch (_) {}
  }
}
