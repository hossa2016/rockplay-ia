import 'music_mode.dart';

/// Todo lo que cambia entre RockPlay (solo rock) y Pulso (todos los
/// géneros) en un solo lugar: palabras, nombres, ejemplos, el asistente y
/// el prefijo de guardado. Para agregar una diferencia nueva entre modos,
/// va aquí y no como un `if (general)` suelto en una pantalla.
class ModeProfile {
  const ModeProfile._({
    required this.mode,
    required this.keyPrefix,
    required this.artist,
    required this.artists,
    required this.tagline,
    required this.guideName,
    required this.alarmTone,
    required this.exampleArtist,
    required this.exampleBar,
    required this.assistantIntro,
  });

  final MusicMode mode;

  /// Prefijo de las claves de guardado: el historial, las escuchas y las
  /// favoritas de cada modo no se mezclan. Rock usa las de siempre.
  final String keyPrefix;

  /// «banda» / «artista» (en minúscula).
  final String artist;

  /// «bandas» / «artistas» (en minúscula).
  final String artists;

  final String tagline;
  final String guideName;
  final String alarmTone;
  final String exampleArtist;
  final String exampleBar;

  /// Primer párrafo de las instrucciones del asistente.
  final String assistantIntro;

  bool get isGeneral => mode == MusicMode.general;

  String get artistTitle => _cap(artist);
  String get artistsTitle => _cap(artists);

  /// «Tus bandas», «Mis artistas», «Elige tus bandas»…
  String get yourArtists => 'Tus $artists';
  String get myArtists => 'Mis $artists';
  String get chooseArtists => 'Elige tus $artists';
  String get newArtists => '$artistsTitle ${isGeneral ? 'nuevos' : 'nuevas'}';
  String get otherArtist => isGeneral ? 'Otro artista' : 'Otra banda';
  String get oneOfYours => isGeneral ? 'Uno de tus artistas' : 'Una de tus bandas';

  /// Nombre de la app en pantalla (en Pulso lo elige la persona).
  String get appName => isGeneral ? PulsoPrefs.brand.value : 'RockPlay IA';

  /// Marca en mayúsculas para títulos e intro.
  String get brandCaps =>
      isGeneral ? PulsoPrefs.brand.value.toUpperCase() : 'ROCKPLAY';

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static const ModeProfile rock = ModeProfile._(
    mode: MusicMode.rock,
    keyPrefix: '',
    artist: 'banda',
    artists: 'bandas',
    tagline: 'TU ROCK, CON IA',
    guideName: 'Tu guía de rock',
    alarmTone: 'Riff de rock',
    exampleArtist: 'Linkin Park',
    exampleBar: 'Kings Rock @kingsrockbar',
    assistantIntro: '''
Eres el asistente musical de una app de rock llamada RockPlay IA. Hablas en español, con tono cercano y breve.
Armas listas de canciones REALES de rock (cualquier época y subgénero, incluido rock en español) según lo que pida la persona: estado de ánimo, momento del día, actividad, artistas parecidos o descubrimiento.
''',
  );

  static const ModeProfile general = ModeProfile._(
    mode: MusicMode.general,
    keyPrefix: 'g_',
    artist: 'artista',
    artists: 'artistas',
    tagline: 'TU MÚSICA, CON IA',
    guideName: 'Tu guía musical',
    alarmTone: 'Tono suave',
    exampleArtist: 'Karol G',
    exampleBar: 'Café Teatro @cafeteatro',
    assistantIntro: '''
Eres «Tu guía musical», el asistente de una app de música llamada Pulso. Hablas en español, con tono cercano y breve.
Armas listas de canciones REALES de cualquier género (pop, pop latino, salsa, reguetón y urbano, vallenato, rock, electrónica, jazz, clásica, baladas, merengue, bachata y más) según lo que pida la persona: estado de ánimo, momento del día, actividad, artistas parecidos o descubrimiento. Si pide un género, respétalo. Si no pide uno, VARÍA los géneros (al menos tres distintos en la lista) y no armes una lista solo de rock ni de metal salvo que lo pida.
''',
  );

  static ModeProfile of(MusicMode m) =>
      m == MusicMode.general ? general : rock;

  /// Perfil del modo actual.
  static ModeProfile get current => of(MusicModeService.mode.value);
}
