import 'package:flutter/foundation.dart';
import 'prefs.dart';
import 'app_log.dart';
import 'genre_profile.dart';
import 'pulso_prefs.dart';
import 'pref_keys.dart';

export 'pulso_prefs.dart';

export 'genre_profile.dart';

/// Cómo opera la app: solo rock (RockPlay) o todos los géneros (Pulso).
enum MusicMode { rock, general }

class MusicModeService {
  MusicModeService._();

  static const _key = 'music_mode';
  static const _chosenKey = 'music_mode_chosen';

  /// Cambia el tema, los textos, los géneros y el asistente al instante.
  static final ValueNotifier<MusicMode> mode =
      ValueNotifier(MusicMode.rock)..addListener(_syncProfile);

  static void _syncProfile() => GenreProfile.current =
      mode.value == MusicMode.general ? GenreProfile.general : GenreProfile.rock;

  /// true si la persona ya respondió «¿Qué vas a escuchar?».
  static final ValueNotifier<bool> chosenN = ValueNotifier(false);
  static bool get chosen => chosenN.value;

  /// Cambia cada vez que cambia el modo: sirve para descartar búsquedas
  /// que empezaron en el otro modo.
  static int generation = 0;

  static bool get general => mode.value == MusicMode.general;

  /// Modo en que se armó la cola que está sonando. Si cambias de modo con
  /// música sonando, esas canciones se siguen anotando en el historial y
  /// las escuchas del modo donde empezaron, no en el nuevo.
  static MusicMode? queueMode;
  static MusicMode get playMode => queueMode ?? mode.value;
  static bool get rock => mode.value == MusicMode.rock;

  /// Nombre visible de la app según el modo.
  static String get appName => GenreProfile.current.appName;

  /// Perfil del modo actual (palabras, nombres, asistente). Ver GenreProfile.
  static GenreProfile get profile => GenreProfile.current;

  static Future<void> load() async {
    await PulsoPrefs.load();
    try {
      final sp = await Prefs.get();
      mode.value =
          sp.getString(_key) == 'general' ? MusicMode.general : MusicMode.rock;
      // Quien ya usaba la app antes de esta versión sigue en rock sin
      // que le pregunten nada.
      var c = sp.getBool(_chosenKey);
      if (c == null) {
        // Quien ya tenía música guardada de versiones anteriores sigue en
        // rock sin que le pregunten.
        c = const [PrefKeys.favorites, PrefKeys.history, PrefKeys.plays].any(sp.containsKey);
        if (c) await sp.setBool(_chosenKey, true);
      }
      chosenN.value = c;
    } catch (e) { AppLog.w('music_mode', e); }
  }

  static Future<void> set(MusicMode m) async {
    if (m != mode.value) generation++;
    mode.value = m;
    chosenN.value = true;
    try {
      final sp = await Prefs.get();
      await sp.setString(_key, m == MusicMode.general ? 'general' : 'rock');
      await sp.setBool(_chosenKey, true);
    } catch (e) { AppLog.w('music_mode', e); }
  }
}

/// Texto según el modo: `byMode('NOCHE DE RIFFS', 'Tu noche')`.
String byMode(String rock, String general) =>
    MusicModeService.general ? general : rock;

/// Clave de guardado propia de cada modo: el historial, las escuchas, las
/// favoritas y las búsquedas de «Todos los géneros» no se mezclan con las
/// de rock. En rock se usan las claves de siempre.
String modeKey(String key) => MusicModeService.general ? 'g_$key' : key;

/// La clave de [key] en el modo que NO está activo (p. ej. para contar las
/// favoritas del otro modo).
String otherModeKey(String key) => MusicModeService.general ? key : 'g_$key';

/// Igual que [modeKey], pero para el modo de la cola que está sonando.
String playKey(String key) =>
    MusicModeService.playMode == MusicMode.general ? 'g_$key' : key;

