import 'pulso_prefs.dart';

/// Todo lo que cambia entre «Solo rock» y «Todos los géneros», en un solo
/// lugar. Antes cada pantalla y servicio tenía su propio «si es rock…».
/// Para crear un modo nuevo (por ejemplo, solo vallenato) basta con
/// agregar otro perfil aquí.
///
/// Ojo: las claves de guardado (historial, cachés) NO viven aquí; siguen
/// con [modeKey] para no perder lo que ya está guardado.
class GenreProfile {
  /// «de rock» / «de música»: para frases como «emisora de rock».
  final String ofMusic;

  /// Para el locutor: «de rock» / «de música variada».
  final String stationKind;

  /// Bares de la ciudad: «de rock» / «con música en vivo».
  final String barsKind;

  /// Especialidad del ingeniero de sonido de la IA.
  final String soundExpertise;

  /// Tono de la voz del locutor (más grave en rock).
  final double voicePitch;

  /// Preajuste del ecualizador por defecto.
  final String eqDefault;

  /// Géneros que se buscan en los conciertos (texto para la IA).
  final String concertScope;

  /// Géneros que la IA puede poner en cada concierto.
  final String concertGenres;

  /// Despertador de respaldo (canal, nombre, descripción y sonido).
  final String alarmChannel;
  final String alarmName;
  final String alarmDescription;
  final String alarmSound;

  /// «banda»/«bandas» o «artista»/«artistas» (en minúscula).
  final String artist;
  final String artists;

  /// Lema de la intro, nombre del asistente y nombre del tono incluido.
  final String tagline;
  final String guideName;
  final String alarmTone;

  /// Ejemplos para los campos de texto.
  final String exampleArtist;
  final String exampleBar;

  /// Primer párrafo de las instrucciones del asistente.
  final String assistantIntro;

  bool get isGeneral => identical(this, general);

  /// «Tus bandas», «Mis artistas», «Elige tus bandas»…
  String get yourArtists => 'Tus $artists';
  String get myArtists => 'Mis $artists';
  String get chooseArtists => 'Elige tus $artists';
  String get newArtists =>
      '${artists[0].toUpperCase()}${artists.substring(1)} ${isGeneral ? 'nuevos' : 'nuevas'}';
  String get otherArtist => isGeneral ? 'Otro artista' : 'Otra banda';
  String get oneOfYours => isGeneral ? 'Uno de tus artistas' : 'Una de tus bandas';

  /// Nombre de la app en pantalla (en Pulso lo elige la persona).
  String get appName => isGeneral ? PulsoPrefs.brand.value : 'RockPlay IA';

  /// Marca en mayúsculas para títulos e intro.
  String get brandCaps =>
      isGeneral ? PulsoPrefs.brand.value.toUpperCase() : 'ROCKPLAY';

  const GenreProfile({
    required this.ofMusic,
    required this.stationKind,
    required this.barsKind,
    required this.soundExpertise,
    required this.voicePitch,
    required this.eqDefault,
    required this.concertScope,
    required this.concertGenres,
    required this.alarmChannel,
    required this.alarmName,
    required this.alarmDescription,
    required this.alarmSound,
    required this.artist,
    required this.artists,
    required this.tagline,
    required this.guideName,
    required this.alarmTone,
    required this.exampleArtist,
    required this.exampleBar,
    required this.assistantIntro,
  });

  static const rock = GenreProfile(
    ofMusic: 'de rock',
    stationKind: 'de rock',
    barsKind: 'de rock',
    soundExpertise: 'rock',
    voicePitch: 0.92,
    eqDefault: 'Rock',
    concertScope: 'de rock: rock clásico, hard rock, metal y sus variantes, '
        'punk, hardcore, ska punk, grunge, rock alternativo, indie rock, '
        'post-punk, stoner y rock en español',
    concertGenres:
        'rock|metal|punk|grunge|alternativo|indie|rock en español|festival',
    alarmChannel: 'rp_alarm_backup',
    alarmName: 'Despertador (respaldo)',
    alarmDescription: 'Riff guardado en el celular si la música no arranca',
    alarmSound: 'rock_riff',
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

  static const general = GenreProfile(
    ofMusic: 'de música',
    stationKind: 'de música variada',
    barsKind: 'con música en vivo',
    soundExpertise: 'todos los géneros musicales',
    voicePitch: 1.05,
    eqDefault: 'Pop',
    concertScope: 'de todos los géneros: pop, pop latino, salsa, reguetón y '
        'urbano, vallenato, merengue, bachata, rock, electrónica, jazz, '
        'música clásica, baladas y regional',
    concertGenres:
        'pop|salsa|urbano|vallenato|rock|electrónica|jazz|clásica|baladas|tropical|festival',
    alarmChannel: 'rp_alarm_backup_soft',
    alarmName: 'Despertador (respaldo suave)',
    alarmDescription:
        'Tono suave guardado en el celular si la música no arranca',
    alarmSound: 'soft_chime',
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

  /// El perfil del modo elegido ahora. Lo cambia MusicModeService cuando
  /// cambia el modo (así este archivo no importa el modo: antes se
  /// importaban el uno al otro).
  static GenreProfile current = rock;
}
