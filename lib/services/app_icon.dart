import 'package:flutter/services.dart';

import 'app_log.dart';

/// Ícono de la app en el escritorio (Ajustes › Estilo). Cada opción es un
/// alias de la actividad en el manifiesto; Android muestra el activo.
class AppIcon {
  AppIcon._();

  static const _ch = MethodChannel('rockplay/capture');

  /// (nombre del alias, nombre para mostrar, imagen).
  static const options = <(String, String, String)>[
    ('Original', 'Original', 'assets/app_icons/original.png'),
    ('Rojo', 'Rojo', 'assets/app_icons/rojo.png'),
    ('Dorado', 'Dorado', 'assets/app_icons/dorado.png'),
    ('Bn', 'Blanco y negro', 'assets/app_icons/bn.png'),
    ('Cristal', 'Cristal', 'assets/app_icons/cristal.png'),
  ];

  static bool valid(String id) => options.any((o) => o.$1 == id);

  /// El que está activo ahora (lo dice Android, no una preferencia guardada).
  static Future<String> current() async {
    try {
      final v = await _ch.invokeMethod<String>('getIcon');
      return v != null && valid(v) ? v : 'Original';
    } catch (e) {
      AppLog.w('app_icon', e);
      return 'Original';
    }
  }

  static Future<bool> set(String id) async {
    if (!valid(id)) return false;
    try {
      final ok = await _ch.invokeMethod<bool>('setIcon', {'name': id}) ?? false;
      AppLog.i('app_icon', 'Ícono: $id (${ok ? 'listo' : 'falló'})');
      return ok;
    } catch (e) {
      AppLog.w('app_icon', e);
      return false;
    }
  }
}
