import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apariencia de la app. Se combina con el modo de música (rock o Pulso):
/// cada estilo tiene su versión para cada modo.
enum AppStyle { clasico, amplificador, minimal }

class AppStyleService {
  AppStyleService._();
  static const _key = 'app_style';

  static final ValueNotifier<AppStyle> style = ValueNotifier(AppStyle.clasico);

  static bool get amp => style.value == AppStyle.amplificador;
  static bool get minimal => style.value == AppStyle.minimal;

  static String label(AppStyle s) => switch (s) {
        AppStyle.clasico => 'Clásico',
        AppStyle.amplificador => 'Amplificador',
        AppStyle.minimal => 'Minimal',
      };

  static String describe(AppStyle s) => switch (s) {
        AppStyle.clasico => 'El de siempre: negro, rojo y ámbar',
        AppStyle.amplificador =>
          'Como un equipo de sonido: dorado, naranja, casete y tocadiscos',
        AppStyle.minimal => 'Limpio y tranquilo: casi todo negro y blanco',
      };

  static Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final v = sp.getString(_key);
      style.value = AppStyle.values.firstWhere((s) => s.name == v,
          orElse: () => AppStyle.clasico);
    } catch (_) {}
  }

  static Future<void> set(AppStyle s) async {
    style.value = s;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, s.name);
    } catch (_) {}
  }
}
