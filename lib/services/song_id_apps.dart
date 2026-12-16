import 'package:android_intent_plus/android_intent.dart';

import 'app_log.dart';

/// Respaldo de «¿Qué suena?»: abre Shazam o la búsqueda de canciones de
/// Google (ambos gratis) cuando RockPlay no puede reconocerla.
class SongIdApps {
  SongIdApps._();

  /// Abre Shazam. false si no está instalado.
  static Future<bool> shazam() => _launch(const AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: 'com.shazam.android',
      ));

  /// «¿Qué canción es?» de Google (la app de Google escucha y la busca).
  static Future<bool> google() => _launch(const AndroidIntent(
        action: 'com.google.android.googlequicksearchbox.MUSIC_SEARCH',
      ));

  static Future<bool> _launch(AndroidIntent i) async {
    try {
      await i.launch();
      return true;
    } catch (e) {
      AppLog.w('song_id_apps', e);
      return false;
    }
  }
}
