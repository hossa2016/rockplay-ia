import 'package:shared_preferences/shared_preferences.dart';

/// Punto único para los ajustes guardados en el teléfono.
///
/// Antes cada pantalla pedía su propia copia (95 lugares). Ahora todas
/// comparten una sola, que se abre una vez y queda en memoria.
class Prefs {
  Prefs._();
  static Future<SharedPreferences>? _f;
  static SharedPreferences? _sp;

  /// La copia compartida (se abre la primera vez).
  static Future<SharedPreferences> get() =>
      _f ??= SharedPreferences.getInstance().then((p) => _sp = p);

  /// Ya abierta, sin esperar (null si todavía no).
  static SharedPreferences? get now => _sp;
}
