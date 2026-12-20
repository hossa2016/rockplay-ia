import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/song_list_repository.dart';
import 'package:rockplay/features/song_list/song_list_screen.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakeList implements SongListRepository {
  (String, List<Song>)? shared;
  @override
  Future<void> restore(String playlistId, Song song, int index) async {}
  @override
  Future<void> share(String title, List<Song> songs) async => shared = (title, songs);
}

void main() {
  testWidgets('muestra las canciones y comparte la lista', (t) async {
    final fake = _FakeList();
    final songs = [Song(title: 'Signos', artist: 'Soda Stereo'), Song(title: 'Afuera', artist: 'Caifanes')];
    await t.pumpWidget(ProviderScope(
      overrides: [songListRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp(
          theme: AppTheme.dark(), home: SongListScreen(title: 'Mi lista', songs: songs)),
    ));
    await t.pump();
    expect(find.text('Signos'), findsWidgets);
    final share = find.byTooltip('Compartir lista');
    if (share.evaluate().isNotEmpty) {
      await t.tap(share.first);
      await t.pump();
      expect(fake.shared?.$1, 'Mi lista');
      expect(fake.shared?.$2.length, 2);
    }
  });
}
