import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rockplay/features/library/library_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/features/library/library_viewmodel.dart';
import 'package:rockplay/services/assistant_service.dart';
import 'package:rockplay/data/repositories/catalog_repository.dart';
import 'package:rockplay/data/repositories/library_repository.dart';
import 'package:rockplay/services/music_mode.dart';
import 'package:rockplay/services/playlist_service.dart';

Song _s(String t, String a) => Song(title: t, artist: a, videoId: t);

/// Biblioteca en memoria: solo lo que usa Mi música.
class _FakeLib implements LibraryRepository {
  List<Song> favs = [_s('Lithium', 'Nirvana'), _s('Creep', 'Radiohead')];
  List<Song> hist = [_s('Zombie', 'The Cranberries')];
  int toggles = 0;
  @override
  Future<List<Song>> favorites() async => favs;
  @override
  Future<List<Song>> history() async => hist;
  @override
  Future<int> otherModeFavoritesCount() async => 3;
  @override
  Future<bool> toggleFavorite(Song song) async {
    toggles++;
    return true;
  }

  @override
  Future<void> clearHistory() async => hist = [];
}

/// Listas en memoria.
class _FakePl implements PlaylistRepository {
  final lists = <Playlist>[
    Playlist(id: 'a', name: 'Para correr'),
    Playlist(id: 'b', name: 'Domingo'),
  ];
  final other = <Playlist>[Playlist(id: 'z', name: 'Salsa', mode: 'general')];
  var _n = 0;
  @override
  Future<List<Playlist>> all() async => List.of(lists);
  @override
  Future<List<Playlist>> others() async => List.of(other);
  @override
  Future<Playlist> create(String name) async {
    final p = Playlist(id: 'n${_n++}', name: name);
    lists.add(p);
    return p;
  }

  @override
  Future<int> addMany(String id, List<Song> songs) async {
    lists.firstWhere((p) => p.id == id).songs.addAll(songs);
    return songs.length;
  }

  @override
  Future<(Playlist, int)?> delete(String id) async {
    final i = lists.indexWhere((p) => p.id == id);
    if (i < 0) return null;
    return (lists.removeAt(i), i);
  }

  @override
  Future<void> restore(Playlist p, int index) async => lists.insert(index, p);
  @override
  Future<void> setBoth(String id, bool both) async {
    for (final p in [...lists, ...other]) {
      if (p.id == id) p.mode = both ? 'both' : 'rock';
    }
  }

  @override
  Future<void> rename(String id, String name) async =>
      lists.firstWhere((p) => p.id == id).name = name;
  @override
  Future<void> setOrder(String id, List<Song> songs) async {
    final p = lists.firstWhere((p) => p.id == id);
    p.songs
      ..clear()
      ..addAll(songs);
  }

  @override
  Future<void> removeSong(String id, Song song) async => lists
      .firstWhere((p) => p.id == id)
      .songs
      .removeWhere((x) => x.videoId == song.videoId);
}

/// Catálogo sin internet: solo tus artistas.
class _FakeCat implements CatalogRepository {
  @override
  Future<List<String>> personalArtists() async => const ['Nirvana'];
  @override
  List<String> get modeSeeds => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MemPins extends PinStore {
  List<String> ids = [];
  @override
  Future<List<String>> load() async => ids;
  @override
  Future<void> save(List<String> l) async => ids = l;
}

class _Env {
  final lib = _FakeLib();
  final pl = _FakePl();
  final pins = _MemPins();
  var bumps = 0;
  late final ProviderContainer c;

  _Env({AskAssistant? ask, Future<(String, List<Song>)> Function(String)? parse}) {
    c = ProviderContainer(overrides: [
      musicModeProvider.overrideWithValue(MusicMode.rock),
      libraryRepositoryProvider.overrideWithValue(lib),
      playlistRepositoryProvider.overrideWithValue(pl),
      pinStoreProvider.overrideWithValue(pins),
      // Como bumpLibrary: sube la revisión y todo se vuelve a leer.
      libraryRevisionProvider.overrideWith((ref) => bumps),
      libraryBumpProvider.overrideWithValue(() {
        bumps++;
        c.invalidate(libraryRevisionProvider);
      }),
      catalogRepositoryProvider.overrideWithValue(_FakeCat()),
      if (ask != null) askAssistantProvider.overrideWithValue(ask),
      if (parse != null) importParserProvider.overrideWithValue(parse),
    ]);
    addTearDown(c.dispose);
    c.listen(libraryDataProvider, (_, __) {});
    c.listen(libraryViewModelProvider, (_, __) {});
  }

  LibraryViewModel get vm => c.read(libraryViewModelProvider.notifier);
  Future<LibraryData> data() => c.read(libraryDataProvider.future);
}

void main() {
  test('carga favoritos, historial, listas y lo del otro modo', () async {
    final e = _Env();
    final d = await e.data();
    expect(d.favorites.length, 2);
    expect(d.history.single.title, 'Zombie');
    expect(d.lists.map((p) => p.name), ['Para correr', 'Domingo']);
    expect(d.others.single.name, 'Salsa');
    expect(d.otherFavorites, 3);
  });

  test('fijar sube la lista y se vuelve a leer', () async {
    final e = _Env();
    final d0 = await e.data();
    await e.vm.togglePin(d0.lists[1]);
    final d1 = await e.data();
    expect(d1.lists.map((p) => p.id), ['b', 'a']);
    expect(d1.pinned, {'b'});
    await e.vm.togglePin(d1.lists[0]);
    expect((await e.data()).pinned, isEmpty);
  });

  test('borrar lista y deshacer', () async {
    final e = _Env();
    final d = await e.data();
    final undo = await e.vm.deleteList(d.lists.first);
    expect((await e.data()).lists.map((p) => p.id), ['b']);
    await undo!();
    expect((await e.data()).lists.map((p) => p.id), ['a', 'b']);
  });

  test('quitar favorito y borrar historial avisan a la app', () async {
    final e = _Env();
    await e.data();
    await e.vm.toggleFavorite(e.lib.favs.first);
    expect(e.lib.toggles, 1);
    await e.vm.clearHistory();
    expect((await e.data()).history, isEmpty);
    expect(e.bumps, 2);
  });

  test('filtros por pestaña son independientes', () async {
    final e = _Env();
    e.vm.toggleSearch(SongTab.favorites);
    e.vm.setQuery(SongTab.favorites, 'nir');
    e.vm.setSort(SongTab.history, 2);
    var f = e.c.read(libraryViewModelProvider);
    expect(f.favorites.query, 'nir');
    expect(f.favorites.searching, isTrue);
    expect(f.history.query, '');
    expect(f.history.sort, 2);
    // La lupa otra vez cierra y borra el texto.
    e.vm.toggleSearch(SongTab.favorites);
    f = e.c.read(libraryViewModelProvider);
    expect(f.favorites.searching, isFalse);
    expect(f.favorites.query, '');
  });

  test('lista con IA: guarda, respeta cancelar y usa tu gusto', () async {
    String? asked;
    final e = _Env(ask: (t) async {
      asked = t;
      return AssistantResult(
          '', 'Grunge al volante', [_s('Lithium', 'Nirvana')], 'Groq');
    });
    await e.data();
    final msg = await e.vm.aiList('grunge', cancelled: () => false);
    expect(msg, 'Lista «Grunge al volante» con 1 canciones.');
    expect(asked, contains('Nirvana'));
    expect(e.pl.lists.last.name, 'Grunge al volante');

    final before = e.pl.lists.length;
    final m2 = await e.vm.aiList('punk', cancelled: () => true);
    expect(m2, isNull);
    expect(e.pl.lists.length, before);
  });

  test('importar: vacío avisa; con canciones crea la lista', () async {
    final e = _Env(parse: (t) async => t.isEmpty
        ? ('x', <Song>[])
        : ('Importada', [_s('Persiana americana', 'Soda Stereo')]));
    expect(await e.vm.importText(''), contains('No encontré canciones'));
    expect(await e.vm.importText('Soda Stereo - Persiana americana'),
        'Lista «Importada» con 1 canciones.');
  });

  test('reglas: orden con fijadas, fijar/soltar y filtro', () {
    final l = [
      Playlist(id: 'a', name: 'A'),
      Playlist(id: 'b', name: 'B'),
      Playlist(id: 'c', name: 'C'),
    ];
    expect(LibraryLogic.orderLists(l, ['c', 'a']).map((p) => p.id),
        ['c', 'a', 'b']);
    expect(LibraryLogic.togglePin(['a'], 'b'), ['a', 'b']);
    expect(LibraryLogic.togglePin(['a', 'b'], 'a'), ['b']);
    final songs = [_s('b', 'Zeta'), _s('a', 'Alfa'), _s('c', 'Nirvana')];
    expect(
        LibraryLogic.apply(songs, const SongTabFilter(sort: 1))
            .map((s) => s.title),
        ['a', 'b', 'c']);
    expect(
        LibraryLogic.apply(songs, const SongTabFilter(sort: 2))
            .map((s) => s.artist),
        ['Alfa', 'Nirvana', 'Zeta']);
    expect(
        LibraryLogic.apply(songs, const SongTabFilter(query: 'NIR'))
            .single
            .title,
        'c');
  });

  testWidgets('Mi música: dibuja favoritos y quita uno', (t) async {
    SharedPreferences.setMockInitialValues({});
    final lib = _FakeLib();
    var rev = 0;
    late ProviderContainer c;
    await t.pumpWidget(ProviderScope(
      overrides: [
        musicModeProvider.overrideWithValue(MusicMode.rock),
        libraryRepositoryProvider.overrideWithValue(lib),
        playlistRepositoryProvider.overrideWithValue(_FakePl()),
        pinStoreProvider.overrideWithValue(_MemPins()),
        libraryRevisionProvider.overrideWith((ref) => rev),
        libraryBumpProvider.overrideWithValue(() {
          rev++;
          c.invalidate(libraryRevisionProvider);
        }),
        followedArtistsProvider.overrideWith((ref) async => const []),
      ],
      child: Consumer(builder: (context, ref, _) {
        c = ProviderScope.containerOf(context);
        return const MaterialApp(home: LibraryScreen());
      }),
    ));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Lithium'), findsOneWidget);
    expect(find.text('2 canciones · Recientes'), findsOneWidget);
    await t.tap(find.byTooltip('Quitar de favoritos').first);
    await t.pump(const Duration(milliseconds: 100));
    expect(lib.toggles, 1);
    expect(find.text('Quitada de favoritos'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });
}
