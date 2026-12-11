/// Nombres de las claves de guardado que usan varios archivos a la vez.
/// Antes se escribían como texto en cada uno y un error de tipeo perdía
/// datos sin avisar. Las de un solo archivo siguen allí, junto a su código.
///
/// En «Todos los géneros» se guardan con «g_» delante: ver `modeKey()` y
/// `otherModeKey()` en music_mode.dart.
abstract final class PrefKeys {
  static const String favorites = 'favorites';
  static const String history = 'history';
  static const String plays = 'plays_v1';
  static const String queue = 'queue_v1';
  static const String playlists = 'playlists_v1';
  static const String wasPlaying = 'was_playing';

  /// La misma clave en el modo «Todos los géneros».
  static String general(String key) => 'g_$key';
}
