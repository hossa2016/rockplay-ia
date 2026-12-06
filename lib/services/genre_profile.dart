import 'music_mode.dart';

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
  );

  /// El perfil del modo elegido ahora.
  static GenreProfile get current =>
      MusicModeService.general ? general : rock;
}
