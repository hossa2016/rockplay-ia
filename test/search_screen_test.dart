import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/data/repositories/search_repository.dart';
import 'package:rockplay/features/search/search_viewmodel.dart';
import 'package:rockplay/features/search/search_screen.dart';
import 'package:rockplay/services/music_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rockplay/data/repositories/concert_peek_repository.dart';

class _MemHistory extends SearchHistoryStore {
  @override
  Future<List<String>> load() async => const ['Nirvana'];
  @override
  Future<void> save(List<String> l) async {}
}

class _NoConcerts implements ConcertPeekRepository {
  @override
  Future<int> myBandsWithConcerts() async => 0;
  @override
  Future<List<Concert>> forBand(String band, {int max = 3}) async => const [];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Buscar: intro, búsqueda y resultados', (t) async {
    await t.pumpWidget(ProviderScope(
      overrides: [
        musicModeProvider.overrideWithValue(MusicMode.rock),
        favGenresProvider.overrideWithValue(const []),
        songSearchProvider.overrideWithValue((q) => Stream.value(
            [Song(title: 'Lithium', artist: 'Nirvana', videoId: 'x1')])),
        artistLookupProvider.overrideWithValue((_) async => null),
        searchHistoryStoreProvider.overrideWithValue(_MemHistory()),
        suggestProvider.overrideWithValue((_) async => const []),
        concertPeekRepositoryProvider.overrideWithValue(_NoConcerts()),
        localHitsProvider.overrideWith((ref, q) => const []),
      ],
      child: const MaterialApp(home: SearchScreen()),
    ));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('Lecciones de historia'), findsOneWidget);
    expect(find.text('Grunge'), findsOneWidget);
    expect(find.text('Nirvana'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'lithium');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Lithium'), findsOneWidget);
    expect(find.text('Reproducir'), findsOneWidget);
  });
}
