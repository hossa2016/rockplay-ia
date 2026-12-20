import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/artist_info_service.dart';
import '../../services/concert_service.dart';
import '../../services/radar_service.dart';

export '../../services/artist_info_service.dart' show ArtistInfo, AlbumInfo;
export '../../services/concert_service.dart' show Concert;

/// Ficha de artista: datos de Deezer, biografía, seguirlo y sus conciertos.
abstract interface class ArtistRepository {
  Future<ArtistInfo?> artist(String name);
  Future<String?> bio(String name);
  Future<List<Song>> topTracks(ArtistInfo a);
  Future<List<AlbumInfo>> albums(ArtistInfo a);
  Future<List<Song>> liveSongs(String name);
  Future<List<Song>> albumTracks(AlbumInfo al, String artist);

  Future<bool> isFollowed(String name);

  /// Sigue o deja de seguir; devuelve si quedó siguiendo.
  Future<bool> toggleFollow(String name);

  /// Conciertos de la agenda que son de este artista.
  List<Concert> concertsOf(String name);
  DateTime now();
  void warn(Object e);
}

class AppArtistRepository implements ArtistRepository {
  const AppArtistRepository();
  ArtistInfoService get _svc => ArtistInfoService.instance;

  @override
  Future<ArtistInfo?> artist(String name) => _svc.artist(name);

  @override
  Future<String?> bio(String name) => _svc.bio(name);

  @override
  Future<List<Song>> topTracks(ArtistInfo a) => _svc.topTracks(a.id, a.name);

  @override
  Future<List<AlbumInfo>> albums(ArtistInfo a) => _svc.albums(a.id);

  @override
  Future<List<Song>> liveSongs(String name) => _svc.liveSongs(name);

  @override
  Future<List<Song>> albumTracks(AlbumInfo al, String artist) => _svc.albumTracks(al, artist);

  @override
  Future<bool> isFollowed(String name) => RadarService.instance.isFollowed(name);

  @override
  Future<bool> toggleFollow(String name) => RadarService.instance.toggleFollow(name);

  @override
  List<Concert> concertsOf(String name) => [
        for (final c in ConcertService.instance.state.value.items)
          if (RadarService.matchBand(c, [name]) != null) c,
      ];

  @override
  DateTime now() => DateTime.now();

  @override
  void warn(Object e) => AppLog.w('artist_screen', e);
}

final artistRepositoryProvider =
    Provider<ArtistRepository>((ref) => const AppArtistRepository());
