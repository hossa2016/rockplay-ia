import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';
import '../../services/share_service.dart';

/// Lo que la lista de canciones necesita: «Deshacer» al quitar una de una
/// lista propia y compartir la lista.
abstract interface class SongListRepository {
  /// Vuelve a poner [song] en la lista [playlistId] en [index].
  Future<void> restore(String playlistId, Song song, int index);
  Future<void> share(String title, List<Song> songs);
}

class AppSongListRepository implements SongListRepository {
  const AppSongListRepository();

  @override
  Future<void> restore(String playlistId, Song song, int index) async {
    await PlaylistService.instance.insertSong(playlistId, song, index);
    PlaybackUi.instance.bumpLibrary();
  }

  @override
  Future<void> share(String title, List<Song> songs) => ShareService.list(title, songs);
}

final songListRepositoryProvider =
    Provider<SongListRepository>((ref) => const AppSongListRepository());
