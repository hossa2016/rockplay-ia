import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/mix_service.dart';
import '../../services/playback_service.dart';
import '../../services/rock_history.dart';

export '../../services/rock_history.dart' show RiffTree, RiffLink;

/// Árbol del riff: de quién viene un artista y a quién influyó (IA,
/// verificado en Deezer), y los mixes de raíces o herederos.
abstract interface class RiffRepository {
  Future<RiffTree> tree(String artist);

  /// Borra el árbol guardado para pedirlo de nuevo.
  Future<void> forget(String artist);

  /// Mix con los artistas en orden (30 canciones, 3 por artista).
  Future<List<Song>> mix(List<String> artists);
  Future<void> play(List<Song> songs);
}

class AppRiffRepository implements RiffRepository {
  const AppRiffRepository();

  @override
  Future<RiffTree> tree(String artist) => RockHistory.tree(artist);

  @override
  Future<void> forget(String artist) => RockHistory.forgetTree(artist);

  @override
  Future<List<Song>> mix(List<String> artists) =>
      MixService.buildMix(artists, pick: 30, perArtist: 3, keepOrder: true).last;

  @override
  Future<void> play(List<Song> songs) =>
      PlaybackService.instance.playQueue(songs, 0);
}

final riffRepositoryProvider =
    Provider<RiffRepository>((ref) => const AppRiffRepository());
