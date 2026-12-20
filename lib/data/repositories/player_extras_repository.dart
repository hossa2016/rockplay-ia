import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/player_controller.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/artist_info_service.dart';
import '../../services/auto_continue.dart';
import '../../services/auto_save.dart';
import '../../services/block_service.dart';
import '../../services/cast_service.dart';
import '../../services/cover_color.dart';
import '../../services/dj_voice.dart';
import '../../services/download_service.dart';
import '../../services/embed_bridge.dart';
import '../../services/help_settings.dart';
import '../../services/mix_service.dart';
import '../../services/playback_service.dart';
import '../../services/playback_ui.dart';
import '../../services/radio_now.dart';
import '../../services/radio_service.dart';
import '../../services/share_service.dart';

export '../../core/player_controller.dart' show PlayerController;
export '../../services/cast_service.dart' show CastNow;
export '../../services/playback_ui.dart' show PlaybackUi;
export '../../services/radio_service.dart' show RadioStation;

/// El reproductor (play, cola, repetir…), como interfaz.
final playerControllerProvider =
    Provider<PlayerController>((ref) => PlaybackService.instance);

/// Lo que la pantalla del reproductor muestra y toca fuera del control
/// de reproducción: el video, el locutor, guardar, la TV, bloquear, la
/// radio, compartir y avisos.
abstract interface class PlayerExtras {
  /// Estado de lo que suena (canción, cola, cargando…).
  PlaybackUi get ui;

  // Video incrustado
  ValueNotifier<Rect?> get videoSlot;
  ValueNotifier<bool> get fullscreen;
  ValueListenable<bool> get videoViewAllowed;
  Future<void> reshowVideo();

  // Locutor, guardar y TV
  ValueListenable<bool> get djOn;
  Future<void> setDj(bool v);
  ValueListenable<bool> get autoSaveOn;
  ValueListenable<int> get autoSavedCount;
  ValueListenable<CastNow?> get castNow;
  ValueListenable<bool> get autoContinue;
  bool isDownloaded(Song s);

  // Bloquear y descansar
  Future<void> rest(Song s);
  Future<void> unrest(Song s);
  Future<void> blockSong(Song s);
  Future<void> unblockSong(String label);
  String songLabel(Song s);
  Future<void> blockArtist(String name);
  Future<void> unblockArtist(String name);
  List<String> recentSkips(int n);

  // Radio
  Future<RadioStation?> lastStation();
  Future<bool> isStationSaved(String id);
  Future<void> saveStation(RadioStation s);
  Future<void> removeStation(String id);
  ValueListenable<(String, String)?> get radioSong;
  Future<List<(String, DateTime)>> heard(String station);
  Future<List<Song>> missedToday(String station);
  Future<Song?> saveHeard(String text);

  /// Tus artistas más escuchados.
  Future<List<String>> myArtists();

  /// Artistas que suenan en la emisora; los que también escuchas, primero.
  Future<List<String>> stationArtists(String station, {List<String> mine});
  Future<List<String>> related(String artist, {int limit});
  Future<List<Song>> mix(List<String> artists, {int pick, int perArtist});

  // Varios
  Color? coverColorNow(String url);
  Future<Color?> coverColor(String url);
  Future<void> shareSong(Song s);
  Future<bool> tipSeen(String id);
  Future<void> markTip(String id);
  void warn(String where, Object e);
}

class AppPlayerExtras implements PlayerExtras {
  const AppPlayerExtras();
  EmbedBridge get _e => EmbedBridge.instance;
  BlockService get _b => BlockService.instance;
  RadioService get _r => RadioService.instance;

  @override
  PlaybackUi get ui => PlaybackUi.instance;

  @override
  ValueNotifier<Rect?> get videoSlot => _e.slot;
  @override
  ValueNotifier<bool> get fullscreen => _e.fullscreen;
  @override
  ValueListenable<bool> get videoViewAllowed => _e.videoViewAllowed;
  @override
  Future<void> reshowVideo() => _e.reshowVideo();

  @override
  ValueListenable<bool> get djOn => DjVoice.instance.on;
  @override
  Future<void> setDj(bool v) => DjVoice.instance.set(v);
  @override
  ValueListenable<bool> get autoSaveOn => AutoSave.instance.on;
  @override
  ValueListenable<int> get autoSavedCount => AutoSave.instance.savedCount;
  @override
  ValueListenable<CastNow?> get castNow => CastService.instance.now;
  @override
  ValueListenable<bool> get autoContinue => AutoContinue.on;
  @override
  bool isDownloaded(Song s) => DownloadService.instance.isSaved(s);

  @override
  Future<void> rest(Song s) => _b.rest(s);
  @override
  Future<void> unrest(Song s) => _b.unrest(s);
  @override
  Future<void> blockSong(Song s) => _b.addSong(s);
  @override
  Future<void> unblockSong(String label) => _b.removeSong(label);
  @override
  String songLabel(Song s) => BlockService.songLabel(s);
  @override
  Future<void> blockArtist(String name) => _b.add(name);
  @override
  Future<void> unblockArtist(String name) => _b.remove(name);
  @override
  List<String> recentSkips(int n) => SkipLog.entries.take(n).toList();

  @override
  Future<RadioStation?> lastStation() => _r.last();
  @override
  Future<bool> isStationSaved(String id) => _r.isSaved(id);
  @override
  Future<void> saveStation(RadioStation s) => _r.save(s);
  @override
  Future<void> removeStation(String id) => _r.remove(id);
  @override
  ValueListenable<(String, String)?> get radioSong => RadioNow.song;
  @override
  Future<List<(String, DateTime)>> heard(String station) => RadioNow.history(station);
  @override
  Future<List<Song>> missedToday(String station) => RadioNow.missedToday(station);
  @override
  Future<Song?> saveHeard(String text) => RadioNow.save(text);
  @override
  Future<List<String>> myArtists() => MixService.personalArtists();
  @override
  Future<List<String>> stationArtists(String station, {List<String> mine = const []}) =>
      RadioNow.dnaArtists(station, mine: mine);
  @override
  Future<List<String>> related(String artist, {int limit = 6}) =>
      ArtistInfoService.instance.relatedNames(artist, limit: limit);
  @override
  Future<List<Song>> mix(List<String> artists, {int pick = 30, int perArtist = 3}) =>
      MixService.buildMix(artists, pick: pick, perArtist: perArtist).last;

  @override
  Color? coverColorNow(String url) => CoverColor.peek(url);
  @override
  Future<Color?> coverColor(String url) => CoverColor.of(url);
  @override
  Future<void> shareSong(Song s) => ShareService.song(s);
  @override
  Future<bool> tipSeen(String id) => HelpSettings.tipSeen(id);
  @override
  Future<void> markTip(String id) => HelpSettings.markTip(id, true);
  @override
  void warn(String where, Object e) => AppLog.w(where, e);
}

final playerExtrasProvider = Provider<PlayerExtras>((ref) => const AppPlayerExtras());
