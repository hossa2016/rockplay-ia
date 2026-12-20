import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/mix_def.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/artist_info_service.dart';
import '../../services/backup_service.dart';
import '../../services/block_service.dart';
import '../../services/data_saver.dart';
import '../../services/day_part.dart';
import '../../services/download_service.dart';
import '../../services/local_scene.dart';
import '../../services/mix_service.dart';
import '../../services/music_mode.dart';
import '../../services/playback_ui.dart';
import '../../services/radio_service.dart';
import '../../services/recent_sources.dart';
import '../../services/release_watch.dart';
import '../../services/text_norm.dart';

export '../../services/artist_info_service.dart' show ArtistInfo, AlbumInfo, ReleaseItem;
export '../../services/day_part.dart' show DayPart, dayPart;
export '../../services/music_mode.dart' show MusicMode;
export '../../services/recent_sources.dart' show RecentSource;

/// Todo lo que Inicio necesita fuera de su ViewModel: mixes, lo último que
/// sonó, lanzamientos, escena local, avisos y el modo.
abstract interface class HomeExtras {
  // Modo
  ValueListenable<MusicMode> get mode;
  Future<void> setMode(MusicMode m);
  bool get general;
  bool get rock;
  GenreProfileText get profile;
  ValueListenable<String> get brand;
  ValueListenable<String> get userName;

  // Lo que suena
  ValueListenable<bool> get playing;
  ValueListenable<Song?> get song;

  // Lo último
  Future<void> loadRecents();
  ValueListenable<List<RecentSource>> get recents;
  ValueListenable<int> get radioLastChanged;
  List<Song> downloads({required bool mp3});

  // Mixes
  Stream<List<Song>> mix(List<String> artists,
      {int pick = 40, int perArtist = 6, bool keepOrder = false});
  Stream<List<Song>> genreMix(MixDef d);
  Future<List<String>> tunedArtists();
  Future<bool> online();
  List<Song> offlineMix(List<String> artists);
  Future<List<String>> tuneGenres();
  Future<List<String>> tuneOutGenres();
  List<String> get genreTitles;
  Future<void> setTuneGenres(List<String> add, List<String> out);

  // Artistas y lanzamientos
  Future<ArtistInfo?> artist(String name);
  Future<List<Song>> albumTracks(AlbumInfo a, String artist);
  ValueListenable<int> get freshReleases;
  bool isNewRelease(String albumId);

  /// Sin fotos nuevas en datos móviles (si el usuario lo pidió).
  Future<bool> skipImagesNow();

  // Escena local
  List<MixDef> localMixes(String filter);
  List<String> get localFilters;

  // Avisos
  ValueListenable<int> get backupDone;
  Future<void> exportBackup();
  ValueListenable<String?> get lastStop;
  Future<void> loadStops();
  Future<void> clearStops();

  /// Mismo nombre sin mayúsculas, tildes ni signos.
  bool sameName(String a, String b);
  void warn(Object e);
}

/// Los textos del modo que usa Inicio.
typedef GenreProfileText = ({String newArtists, String artists});

class AppHomeExtras implements HomeExtras {
  const AppHomeExtras();

  @override
  ValueListenable<MusicMode> get mode => MusicModeService.mode;
  @override
  Future<void> setMode(MusicMode m) => MusicModeService.set(m);
  @override
  bool get general => MusicModeService.general;
  @override
  bool get rock => MusicModeService.rock;
  @override
  GenreProfileText get profile => (
        newArtists: MusicModeService.profile.newArtists,
        artists: MusicModeService.profile.artists,
      );
  @override
  ValueListenable<String> get brand => PulsoPrefs.brand;
  @override
  ValueListenable<String> get userName => PulsoPrefs.userName;

  @override
  ValueListenable<bool> get playing => PlaybackUi.instance.playing;
  @override
  ValueListenable<Song?> get song => PlaybackUi.instance.song;

  @override
  Future<void> loadRecents() => RecentSources.instance.load();
  @override
  ValueListenable<List<RecentSource>> get recents => RecentSources.instance.items;
  @override
  ValueListenable<int> get radioLastChanged => RadioService.instance.lastChanged;
  @override
  List<Song> downloads({required bool mp3}) =>
      [for (final o in DownloadService.instance.itemsOf(mp3: mp3)) o.song];

  @override
  Stream<List<Song>> mix(List<String> artists,
          {int pick = 40, int perArtist = 6, bool keepOrder = false}) =>
      MixService.buildMix(artists, pick: pick, perArtist: perArtist, keepOrder: keepOrder);
  @override
  Stream<List<Song>> genreMix(MixDef d) =>
      MixService.buildMix(MixService.pool(d), pick: 70, perArtist: 4, keepOrder: true);
  @override
  Future<List<String>> tunedArtists() => MixService.tunedArtists();
  @override
  Future<bool> online() => MixService.online();
  @override
  List<Song> offlineMix(List<String> artists) => MixService.offlineMix(artists);
  @override
  Future<List<String>> tuneGenres() => MixService.tuneGenres();
  @override
  Future<List<String>> tuneOutGenres() => MixService.tuneOutGenres();
  @override
  List<String> get genreTitles => [for (final g in MixService.genre) g.title];
  @override
  Future<void> setTuneGenres(List<String> add, List<String> out) =>
      MixService.setTuneGenres(add, out);

  @override
  Future<ArtistInfo?> artist(String name) => ArtistInfoService.instance.artist(name);
  @override
  Future<List<Song>> albumTracks(AlbumInfo a, String artist) =>
      ArtistInfoService.instance.albumTracks(a, artist);
  @override
  ValueListenable<int> get freshReleases => ReleaseWatch.fresh;
  @override
  bool isNewRelease(String albumId) => ReleaseWatch.isNew(albumId);
  @override
  Future<bool> skipImagesNow() async {
    final ds = DataSaver.instance;
    return ds.noMobileImages && !await ds.onWifi();
  }

  @override
  List<MixDef> localMixes(String filter) => LocalScene.mixes(filter);
  @override
  List<String> get localFilters => LocalScene.filters;

  @override
  ValueListenable<int> get backupDone => BackupService.done;
  @override
  Future<void> exportBackup() async {
    await BackupService.export();
  }

  @override
  ValueListenable<String?> get lastStop => StopLog.last;
  @override
  Future<void> loadStops() => StopLog.load();
  @override
  Future<void> clearStops() => StopLog.clear();

  @override
  bool sameName(String a, String b) => TextNorm.words(a) == TextNorm.words(b);
  @override
  void warn(Object e) => AppLog.w('home_screen', e);
}

final homeExtrasProvider = Provider<HomeExtras>((ref) => const AppHomeExtras());
