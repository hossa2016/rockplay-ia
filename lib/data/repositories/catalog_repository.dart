import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/artist_info_service.dart';
import '../../services/block_service.dart';
import '../../services/deezer_service.dart';
import '../../services/mix_service.dart';
import '../../services/track_info_service.dart';

export '../../models/mix_def.dart';
export '../../services/artist_info_service.dart' show ArtistInfo, ReleaseItem;
export '../../services/track_info_service.dart' show TrackInfo;

/// Música que no es tuya: artistas, discos nuevos y datos de canciones
/// (Deezer, iTunes y lo que escuchas para elegir semillas).
abstract interface class CatalogRepository {
  /// Artistas que más escuchas (historial, favoritas y listas).
  Future<List<String>> personalArtists();

  /// Artistas de arranque del modo activo.
  List<String> get modeSeeds;

  /// Discos de los últimos meses de [artists].
  Future<List<ReleaseItem>> recentReleases(List<String> artists);

  /// Artistas nuevos parecidos a [seeds] (tope por grupo de [groupOf]).
  Future<List<ArtistInfo>> emerging(List<String> seeds,
      {Map<String, String> groupOf});

  /// Título, artista y álbum corregidos.
  Future<TrackInfo?> trackInfo(String artist, String title);

  /// Artistas parecidos a [artist] (Deezer); null si no lo encuentra.
  Future<List<String>?> similarArtists(String artist);

  /// ¿Bloqueaste a este artista o canal?
  bool isBlockedArtist(String name);
}

class OnlineCatalogRepository implements CatalogRepository {
  const OnlineCatalogRepository();

  @override
  Future<List<String>> personalArtists() => MixService.personalArtists();
  @override
  List<String> get modeSeeds => MixService.modeSeeds;
  @override
  Future<List<ReleaseItem>> recentReleases(List<String> artists) =>
      ArtistInfoService.instance.recentReleases(artists);
  @override
  Future<List<ArtistInfo>> emerging(List<String> seeds,
          {Map<String, String> groupOf = const {}}) =>
      ArtistInfoService.instance.emerging(seeds, groupOf: groupOf);
  @override
  Future<TrackInfo?> trackInfo(String artist, String title) =>
      TrackInfoService.instance.fetch(artist, title);
  @override
  Future<List<String>?> similarArtists(String artist) async =>
      (await DeezerService().similarOnly(artist))?.similar;
  @override
  bool isBlockedArtist(String name) => BlockService.instance.isBlockedAuthor(name);
}

final catalogRepositoryProvider =
    Provider<CatalogRepository>((ref) => const OnlineCatalogRepository());

/// Mixes fijos del modo activo (por género y por momento del día).
abstract final class MixCatalog {
  static List<MixDef> get genre => MixService.genre;
  static List<MixDef> get mood => MixService.mood;
}
