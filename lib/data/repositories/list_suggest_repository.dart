import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/block_service.dart';
import '../../services/deezer_service.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';

/// «Sugeridas» al final de una lista propia: canciones de los artistas que
/// más aparecen en la lista y de parecidos, sin repetir las que ya tiene.
abstract interface class ListSuggestRepository {
  Future<List<Song>> suggestFor(List<Song> songs, {int take = 10});
  Future<bool> add(String playlistId, Song song);
}

class AppListSuggestRepository implements ListSuggestRepository {
  const AppListSuggestRepository();

  /// Los [n] artistas que más se repiten en la lista.
  static List<String> topArtists(List<Song> songs, {int n = 2}) {
    final count = <String, int>{};
    final name = <String, String>{};
    for (final s in songs) {
      final a = s.artist.trim();
      if (a.isEmpty) continue;
      final k = BlockService.normName(a);
      count[k] = (count[k] ?? 0) + 1;
      name.putIfAbsent(k, () => a);
    }
    final keys = count.keys.toList()
      ..sort((a, b) => count[b]!.compareTo(count[a]!));
    return [for (final k in keys.take(n)) name[k]!];
  }

  @override
  Future<List<Song>> suggestFor(List<Song> songs, {int take = 10}) async {
    if (songs.length < 3) return const [];
    final skip = {
      for (final s in songs) BlockService.songKeyOf(s.title, s.artist),
    };
    final out = <Song>[];
    try {
      final d = DeezerService();
      for (final a in topArtists(songs)) {
        final got = await d.continueAfter(a, skip: skip, take: take);
        for (final s in got) {
          if (skip.add(BlockService.songKeyOf(s.title, s.artist))) out.add(s);
        }
        if (out.length >= take) break;
      }
    } catch (e) {
      AppLog.w('sugeridas', e);
    }
    return out.take(take).toList();
  }

  @override
  Future<bool> add(String playlistId, Song song) async {
    final ok = await PlaylistService.instance.addSong(playlistId, song);
    PlaybackUi.instance.bumpLibrary();
    return ok;
  }
}

final listSuggestRepositoryProvider =
    Provider<ListSuggestRepository>((ref) => const AppListSuggestRepository());
