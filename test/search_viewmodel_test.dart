import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/data/repositories/search_repository.dart';
import 'package:rockplay/features/search/search_viewmodel.dart';
import 'package:rockplay/services/music_mode.dart';

/// Recientes en memoria (sin tocar el teléfono).
class _MemHistory extends SearchHistoryStore {
  List<String> saved;
  _MemHistory([this.saved = const []]);
  @override
  Future<List<String>> load() async => saved;
  @override
  Future<void> save(List<String> l) async => saved = l;
}

Song _s(String t) => Song(title: t, artist: 'Soda Stereo', videoId: t);

ProviderContainer _container({
  required SongSearch search,
  Future<ArtistInfo?> Function(String)? artist,
  _MemHistory? history,
  Future<List<String>> Function(String)? suggest,
}) {
  final c = ProviderContainer(overrides: [
    musicModeProvider.overrideWithValue(MusicMode.rock),
    songSearchProvider.overrideWithValue(search),
    artistLookupProvider.overrideWithValue(artist ?? (_) async => null),
    searchHistoryStoreProvider.overrideWithValue(history ?? _MemHistory()),
    suggestProvider.overrideWithValue(suggest ?? (_) async => const []),
  ]);
  addTearDown(c.dispose);
  // Como la pantalla: alguien escucha, así no se descarta.
  c.listen(searchViewModelProvider, (_, __) {});
  return c;
}

void main() {
  test('búsqueda por páginas: la primera quita el «cargando»', () async {
    final pages = StreamController<List<Song>>();
    final c = _container(search: (_) => pages.stream);
    final vm = c.read(searchViewModelProvider.notifier);

    final done = vm.search('  soda stereo ');
    var s = c.read(searchViewModelProvider);
    expect(s.query, 'soda stereo');
    expect(s.loading, isTrue);
    expect(s.searched, isTrue);

    pages.add([_s('Persiana americana')]);
    await Future<void>.delayed(Duration.zero);
    s = c.read(searchViewModelProvider);
    expect(s.loading, isFalse);
    expect(s.more, isTrue);
    expect(s.results.length, 1);

    pages.add([_s('Persiana americana'), _s('De música ligera')]);
    await pages.close();
    await done;
    s = c.read(searchViewModelProvider);
    expect(s.more, isFalse);
    expect(s.results.length, 2);
    expect(s.error, isNull);
  });

  test('error sin resultados muestra el mensaje de conexión', () async {
    final c = _container(search: (_) => Stream.error(Exception('sin red')));
    await c.read(searchViewModelProvider.notifier).search('ghost');
    final s = c.read(searchViewModelProvider);
    expect(s.loading, isFalse);
    expect(s.error, contains('No se pudo buscar'));
  });

  test('una búsqueda nueva descarta la respuesta de la vieja', () async {
    final slow = StreamController<List<Song>>();
    final c = _container(
        search: (q) => q == 'vieja' ? slow.stream : Stream.value([_s('nueva')]));
    final vm = c.read(searchViewModelProvider.notifier);
    unawaited(vm.search('vieja'));
    await vm.search('nueva');
    slow.add([_s('vieja')]);
    await slow.close();
    await Future<void>.delayed(Duration.zero);
    expect(c.read(searchViewModelProvider).results.single.title, 'nueva');
  });

  test('fila de artista solo si el nombre coincide', () async {
    final c = _container(
        search: (_) => const Stream.empty(),
        artist: (q) async => const ArtistInfo('1', 'The Strokes', '', 0));
    final vm = c.read(searchViewModelProvider.notifier);
    await vm.search('strokes');
    await Future<void>.delayed(Duration.zero);
    expect(c.read(searchViewModelProvider).shownArtist?.name, 'The Strokes');

    await vm.search('strokes en vivo');
    await Future<void>.delayed(Duration.zero);
    expect(c.read(searchViewModelProvider).shownArtist, isNull);
  });

  test('recientes: sin repetir, máximo 10, borrar y deshacer', () async {
    final h = _MemHistory(['Nirvana']);
    final c = _container(search: (_) => const Stream.empty(), history: h);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(searchViewModelProvider).history, ['Nirvana']);

    final vm = c.read(searchViewModelProvider.notifier);
    await vm.search('nirvana');
    await vm.search('Ghost');
    expect(c.read(searchViewModelProvider).history, ['Ghost', 'nirvana']);
    expect(h.saved, ['Ghost', 'nirvana']);

    final old = vm.clearHistory();
    expect(c.read(searchViewModelProvider).history, isEmpty);
    vm.restoreHistory(old);
    expect(c.read(searchViewModelProvider).history, ['Ghost', 'nirvana']);

    expect(
        SearchLogic.pushHistory(List.generate(10, (i) => '$i'), 'x').length, 10);
  });

  test('sugerencias tras 300 ms y no con menos de 2 letras', () async {
    final c = _container(
        search: (_) => const Stream.empty(),
        suggest: (q) async => ['$q - Uno', q]);
    final vm = c.read(searchViewModelProvider.notifier);
    vm.onTyping('g');
    await Future<void>.delayed(const Duration(milliseconds: 350));
    expect(c.read(searchViewModelProvider).showSuggestions, isFalse);

    vm.onTyping('gho');
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final s = c.read(searchViewModelProvider);
    expect(s.showSuggestions, isTrue);
    expect(s.suggestions.first, 'gho - Uno');

    await vm.search('gho');
    expect(c.read(searchViewModelProvider).showSuggestions, isFalse);
  });

  test('reglas: géneros por modo, nombre igual, letra y palabras', () {
    expect(
        SearchLogic.genres(general: false, filter: 'Todos', favGenres: const []),
        SearchLogic.rockGenres);
    expect(
        SearchLogic.genres(
            general: true, filter: 'Mis géneros', favGenres: const ['Salsa']),
        ['Salsa']);
    expect(
        SearchLogic.genres(general: true, filter: 'Mis géneros', favGenres: const []),
        SearchLogic.generalGenres);
    expect(
        SearchLogic.genres(general: true, filter: 'En español', favGenres: const []),
        SearchLogic.spanishGenres);
    expect(SearchLogic.sameName('The Strokes', 'strokes'), isTrue);
    expect(SearchLogic.sameName('Ghost', 'Ghostemane'), isFalse);
    expect(SearchLogic.looksLikeLyric('una luz que no se apaga'), isTrue);
    expect(SearchLogic.looksLikeLyric('soda stereo'), isFalse);
    expect(SearchLogic.words('  Canción   ÁRBOL '), ['cancion', 'arbol']);
  });
}
