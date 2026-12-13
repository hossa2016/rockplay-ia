import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/downloads_repository.dart';
import 'package:rockplay/features/offline/offline_viewmodel.dart';
import 'package:rockplay/models/song.dart';

OfflineEntry _e(String title, String artist,
        {String album = '', String image = '', int at = 0}) =>
    OfflineEntry(
        Song(
            title: title,
            artist: artist,
            album: album,
            image: image,
            url: '',
            videoId: '',
            query: ''),
        '/m/$title',
        100,
        at);

/// Repositorio falso: solo lo que usa el ViewModel.
class _FakeDownloads extends Fake implements DownloadsRepository {
  final ValueNotifier<int> rev = ValueNotifier<int>(0);
  List<OfflineEntry> items = [];
  int sort = 0;
  final List<String> removed = [];
  final Map<String, List<Song>> lists = {};
  Set<String> broken = {};

  @override
  ValueListenable<int> get revision => rev;
  @override
  Future<void> load() async {}
  @override
  List<OfflineEntry> itemsOf({required bool mp3}) => items;
  @override
  Future<int> sortOf({required bool mp3}) async => sort;
  @override
  Future<void> setSort({required bool mp3, required int sort}) async =>
      this.sort = sort;
  @override
  bool get generalMode => false;
  @override
  Future<void> remove(Song s) async {
    removed.add(s.title);
    items = [for (final o in items) if (o.song.title != s.title) o];
    rev.value++;
  }

  @override
  Future<Song> importFile(String path, String name) async {
    if (broken.contains(name)) throw Exception('dañado');
    return _e(name, 'Yo').song;
  }

  @override
  Future<int> addToList(String listId, List<Song> songs) async {
    (lists[listId] ??= []).addAll(songs);
    return songs.length;
  }
}

void main() {
  late _FakeDownloads fake;
  late ProviderContainer c;
  OfflineViewModel vm() => c.read(offlineViewModelProvider(true).notifier);
  OfflineState st() => c.read(offlineViewModelProvider(true));

  setUp(() {
    fake = _FakeDownloads()
      ..items = [
        _e('Zombie', 'The Cranberries', album: 'No Need'),
        _e('Animal', 'Ácido', album: 'Uno (1994)'),
        _e('Beat It', 'Michael Jackson', album: 'Thriller', image: 'x'),
        _e('Billie Jean', 'Michael Jackson', album: 'Thriller'),
      ];
    c = ProviderContainer(
        overrides: [downloadsRepositoryProvider.overrideWithValue(fake)]);
    c.listen(offlineViewModelProvider(true), (_, __) {});
  });
  tearDown(() => c.dispose());

  test('carga el orden guardado y ordena por título sin acentos', () async {
    fake.sort = 1;
    c.dispose();
    c = ProviderContainer(
        overrides: [downloadsRepositoryProvider.overrideWithValue(fake)]);
    c.listen(offlineViewModelProvider(true), (_, __) {});
    await Future<void>.delayed(Duration.zero);
    expect(st().sort, 1);
    expect(vm().items().map((o) => o.song.title),
        ['Animal', 'Beat It', 'Billie Jean', 'Zombie']);
  });

  test('cambiar el orden se guarda', () {
    vm().setSort(2);
    expect(fake.sort, 2);
    expect(vm().items().first.song.artist, 'Ácido');
  });

  test('buscar ignora acentos y mayúsculas', () {
    vm().setQuery('acido');
    expect(vm().items().single.song.title, 'Animal');
  });

  test('por artista: «The» no cuenta y se abre el grupo', () {
    vm().setGroup(OfflineGroup.artist);
    expect(vm().showGroups, isTrue);
    final g = vm().groups();
    expect(g.map((r) => r.badge), ['A', 'T', 'M']);
    final mj = g.firstWhere((r) => r.label == 'Michael Jackson');
    expect(mj.count, 2);
    vm().openGroup(mj.key, mj.label);
    expect(vm().showGroups, isFalse);
    expect(vm().items().length, 2);
    vm().closeGroup();
    expect(st().open, isNull);
  });

  test('por álbum lleva portada y por año agrupa los que no tienen', () {
    vm().setGroup(OfflineGroup.album);
    final thriller = vm().groups().firstWhere((r) => r.count == 2);
    expect(thriller.cover?.title, 'Beat It');
    vm().setGroup(OfflineGroup.year);
    expect(vm().groups().single.label, 'Sin año');
  });

  test('borrar deslizando esconde y deshacer la devuelve', () async {
    final o = fake.items.first;
    vm().hide(o);
    expect(vm().items().length, 3);
    vm().undoDelete(o);
    expect(vm().items().length, 4);
    vm().hide(o);
    await vm().confirmDelete(o);
    expect(fake.removed, ['Zombie']);
    expect(st().pending, isEmpty);
    expect(vm().items().length, 3);
  });

  test('cargar MP3: los dañados no frenan a los demás y van a la lista',
      () async {
    fake.broken = {'malo.mp3'};
    final r = await vm().importFiles(
        [('/a', 'uno.mp3'), ('/b', 'malo.mp3'), ('/c', 'dos.mp3')], 'L1');
    expect(r.added, 2);
    expect(r.failed, 1);
    expect(fake.lists['L1']!.length, 2);
    expect(st().importing, isFalse);
  });

  test('las letras del índice siguen el orden', () {
    vm().setSort(3);
    expect(vm().items().map(vm().letterOf).toList(), ['N', 'T', 'T', 'U']);
  });
}
