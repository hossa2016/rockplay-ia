import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../models/song.dart';
import '../services/alarm_service.dart';
import '../services/concert_service.dart';
import '../services/rock_history.dart';

/// Direcciones de todas las pantallas. Qué pantalla abre cada una está en
/// lib/app_router.dart; aquí no se importan pantallas, así cualquiera puede
/// abrir otra sin ciclos.
abstract final class RoutePath {
  static const home = '/';
  static const player = '/reproductor';
  static const artist = '/artista';
  static const songList = '/lista';
  static const artistMix = '/mix-artista';
  static const radio = '/radio';
  static const eq = '/ecualizador';
  static const followed = '/artistas-seguidos';
  static const stats = '/tus-numeros';
  static const friends = '/con-amigos';
  static const monthCard = '/tarjeta-mes';

  static const liveHub = '/en-vivo';
  static const concerts = '/conciertos';
  static const prep = '/previa';
  static const passport = '/pasaporte';
  static const yearLive = '/tu-ano-en-vivo';
  static const flyers = '/flyers';
  static const flyerConfirm = '/flyer-nuevo';

  static const learnHub = '/aprender';
  static const lessons = '/lecciones';
  static const lesson = '/leccion';
  static const trivia = '/trivia';

  static const labHub = '/laboratorio';
  static const pogo = '/pogo';
  static const riffTree = '/arbol-riff';
  static const ampTuner = '/afinador';
  static const recordLog = '/bitacora';

  static const settings = '/ajustes';
  static const musicMode = '/ajustes-modo';
  static const aiKeys = '/ajustes-ia';
  static const keySend = '/compartir-claves';
  static const keyReceive = '/recibir-claves';
  static const taste = '/gustos';
  static const seedBands = '/tus-bandas';
  static const data = '/datos';
  static const phoneGuide = '/guia-telefono';
  static const log = '/registro';

  static const alarmEdit = '/alarma';
  static const alarmRing = '/alarma-sonando';
  static const onboarding = '/bienvenida';
}

/// Lo que necesita la lista de canciones (ver SongListScreen).
class SongListArgs {
  const SongListArgs({
    required this.title,
    this.subtitle = '',
    this.colors,
    this.stream,
    this.songs,
    this.onRemove,
    this.onDeleteList,
    this.emptyMessage = 'No hay canciones todavía.',
    this.playlistId,
    this.onTune,
  });
  final String title;
  final String subtitle;
  final List<Color>? colors;
  final Stream<List<Song>>? stream;
  final List<Song>? songs;
  final Future<void> Function(Song song)? onRemove;
  final VoidCallback? onDeleteList;
  final String emptyMessage;
  final String? playlistId;
  final VoidCallback? onTune;
}

class PrepRouteArgs {
  const PrepRouteArgs(this.band, this.concert);
  final String band;
  final Concert? concert;
}

class FlyerRouteArgs {
  const FlyerRouteArgs(this.text);
  final String text;
}

extension AppRouterContext on BuildContext {
  /// La navegación de la app: `context.router.openArtist('Caifanes')`.
  GoRouter get router => GoRouter.of(this);
}

/// Una función por pantalla con datos, para que el compilador revise lo que
/// se le pasa. Las que no llevan datos se abren con [open].
extension AppRoutes on GoRouter {
  static String _with(String path, String name, String? value) =>
      value == null || value.isEmpty
          ? path
          : Uri(path: path, queryParameters: {name: value}).toString();

  /// Abre una pantalla sin datos: `open(RoutePath.eq)`.
  Future<T?> open<T extends Object?>(String path) => push<T>(path);

  /// [from]: de dónde sale el reproductor (estilo Cristal).
  Future<void> openPlayer({Rect? from}) =>
      push<void>(RoutePath.player, extra: from);

  Future<void> openArtist(String name) =>
      push<void>(_with(RoutePath.artist, 'nombre', name));

  Future<void> openSongList(SongListArgs args) =>
      push<void>(RoutePath.songList, extra: args);

  Future<void> openArtistMix(String artist) =>
      push<void>(_with(RoutePath.artistMix, 'nombre', artist));

  Future<void> openRadio(String query) =>
      push<void>(_with(RoutePath.radio, 'q', query));

  /// Devuelve la banda que se quiso escuchar, si hubo una.
  Future<String?> openConcerts({String? band}) =>
      push<String>(_with(RoutePath.concerts, 'banda', band));

  Future<void> openPrep(String band, Concert? concert) =>
      push<void>(RoutePath.prep, extra: PrepRouteArgs(band, concert));

  Future<void> openFlyerConfirm(String text) =>
      push<void>(RoutePath.flyerConfirm, extra: FlyerRouteArgs(text));

  Future<void> openLesson(Lesson lesson) =>
      push<void>(RoutePath.lesson, extra: lesson);

  /// [code]: un código de gusto (rpt1) o de banda (rpb1) que llegó.
  Future<void> openFriends({String? code}) =>
      push<void>(_with(RoutePath.friends, 'codigo', code));

  Future<void> openRiffTree(String artist) =>
      push<void>(_with(RoutePath.riffTree, 'nombre', artist));

  /// [summary]: un MonthSummary (vive en features/stats).
  Future<void> openMonthCard(Object summary) =>
      push<void>(RoutePath.monthCard, extra: summary);

  Future<void> openAlarmEdit([Alarm? alarm]) =>
      push<void>(RoutePath.alarmEdit, extra: alarm);

  Future<void> openAlarmRing(Alarm alarm) =>
      push<void>(RoutePath.alarmRing, extra: alarm);
}
