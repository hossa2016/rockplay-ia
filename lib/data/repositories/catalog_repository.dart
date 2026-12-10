import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/artist_info_service.dart';
import '../../services/mix_service.dart';
import '../../services/track_info_service.dart';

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
}

final catalogRepositoryProvider =
    Provider<CatalogRepository>((ref) => const OnlineCatalogRepository());
