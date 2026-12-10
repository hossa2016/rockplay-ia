import 'package:flutter/foundation.dart';

import 'prefs.dart';

/// Si el menú del carro (Android Auto) muestra Favoritos, Historial y
/// emisoras. El servicio de música tiene que estar abierto a otras apps para
/// que el carro lo encuentre, y el plugin no deja saber quién pregunta: sin
/// carro, apagarlo evita que cualquier app instalada lea esas listas.
class AutoBrowse {
  AutoBrowse._();
  static const String _key = 'auto_browse_v1';
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);

  static Future<void> load() async {
    on.value = (await Prefs.get()).getBool(_key) ?? true;
  }

  static Future<void> setEnabled(bool v) async {
    on.value = v;
    await (await Prefs.get()).setBool(_key, v);
  }
}
