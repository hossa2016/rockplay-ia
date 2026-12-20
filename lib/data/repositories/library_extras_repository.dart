import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/app_log.dart';
import '../../services/artist_info_service.dart';
import '../../services/download_service.dart';
import '../../services/import_service.dart';
import '../../services/music_mode.dart';
import '../../services/radar_service.dart';

export '../../services/artist_info_service.dart' show ArtistInfo;
export '../../services/music_mode.dart' show MusicMode;

/// Lo que Mi música necesita además de favoritos y listas: artistas que
/// sigues, descargas, importar y cambiar de modo.
abstract interface class LibraryExtrasRepository {
  Future<List<String>> followed();

  /// Sigue o deja de seguir; true si quedó siguiendo.
  Future<bool> toggleFollow(String artist);
  Future<ArtistInfo?> artist(String name);

  /// Sube cuando cambian las descargas.
  ValueListenable<int> get downloadsRevision;
  int downloadsCount({required bool mp3});
  bool get hasDownloads;

  /// El texto es un enlace de lista de YouTube.
  bool isYoutubeList(String text);
  Future<void> setMode(MusicMode m);
  void warn(Object e);
}

class AppLibraryExtrasRepository implements LibraryExtrasRepository {
  const AppLibraryExtrasRepository();

  @override
  Future<List<String>> followed() => RadarService.instance.followed();

  @override
  Future<bool> toggleFollow(String artist) => RadarService.instance.toggleFollow(artist);

  @override
  Future<ArtistInfo?> artist(String name) => ArtistInfoService.instance.artist(name);

  @override
  ValueListenable<int> get downloadsRevision => DownloadService.instance.revision;

  @override
  int downloadsCount({required bool mp3}) => DownloadService.instance.itemsOf(mp3: mp3).length;

  @override
  bool get hasDownloads => DownloadService.instance.items.isNotEmpty;

  @override
  bool isYoutubeList(String text) => ImportService.isYoutube(text);

  @override
  Future<void> setMode(MusicMode m) => MusicModeService.set(m);

  @override
  void warn(Object e) => AppLog.w('library_screen', e);
}

final libraryExtrasProvider =
    Provider<LibraryExtrasRepository>((ref) => const AppLibraryExtrasRepository());
