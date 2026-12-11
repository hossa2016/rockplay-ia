import 'package:flutter/foundation.dart';

import 'app_log.dart';
import 'prefs.dart';

/// Ajustes propios del modo «Todos los géneros» y del saludo.
class PulsoPrefs {
  PulsoPrefs._();

  /// Géneros que más te gustan (Buscar → «Mis géneros», conciertos,
  /// asistente y orden de los mixes en Inicio).
  static final ValueNotifier<List<String>> favGenres =
      ValueNotifier(const ['Pop', 'Salsa', 'Vallenato', 'Rock']);

  /// Nombre de la app en pantalla en el modo Pulso.
  static final ValueNotifier<String> brand = ValueNotifier('Pulso');

  /// Tu nombre para el saludo de Inicio (vacío = sin nombre).
  static final ValueNotifier<String> userName = ValueNotifier('');

  static const allGenres = [
    'Pop',
    'Pop latino',
    'Salsa',
    'Reguetón',
    'Vallenato',
    'Rock',
    'Electrónica',
    'Jazz',
    'Clásica',
    'Baladas',
  ];

  static Future<void> load() async {
    try {
      final sp = await Prefs.get();
      final g = sp.getStringList('pulso_fav_genres');
      if (g != null && g.isNotEmpty) favGenres.value = g;
      brand.value = sp.getString('pulso_brand') ?? 'Pulso';
      userName.value = sp.getString('user_name') ?? '';
    } catch (e) { AppLog.w('music_mode', e); }
  }

  static Future<void> setGenres(List<String> g) async {
    favGenres.value = List.unmodifiable(g);
    try {
      final sp = await Prefs.get();
      await sp.setStringList('pulso_fav_genres', g);
    } catch (e) { AppLog.w('music_mode', e); }
  }

  static Future<void> setBrand(String b) async {
    brand.value = b.trim().isEmpty ? 'Pulso' : b.trim();
    try {
      final sp = await Prefs.get();
      await sp.setString('pulso_brand', brand.value);
    } catch (e) { AppLog.w('music_mode', e); }
  }

  static Future<void> setUserName(String n) async {
    userName.value = n.trim();
    try {
      final sp = await Prefs.get();
      await sp.setString('user_name', userName.value);
    } catch (e) { AppLog.w('music_mode', e); }
  }
}
