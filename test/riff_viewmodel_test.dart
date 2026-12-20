import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/riff/riff_viewmodel.dart';
import 'package:rockplay/models/song.dart';

class _FakeRiff implements RiffRepository {
  int asked = 0;
  final forgotten = <String>[];
  List<String>? mixed;
  List<Song>? played;

  @override
  Future<RiffTree> tree(String artist) async {
    asked++;
    return const RiffTree([RiffLink('The Police', 'el reggae-rock')], [RiffLink('Zoé', '')]);
  }

  @override
  Future<void> forget(String artist) async => forgotten.add(artist);
  @override
  Future<List<Song>> mix(List<String> artists) async {
    mixed = artists;
    return [Song(title: 'X', artist: artists.first)];
  }

  @override
  Future<void> play(List<Song> songs) async => played = songs;
}

void main() {
  late _FakeRiff fake;
  late ProviderContainer c;
  setUp(() {
    fake = _FakeRiff();
    c = ProviderContainer(overrides: [riffRepositoryProvider.overrideWithValue(fake)]);
  });
  tearDown(() => c.dispose());

  test('el mix lleva la rama y al final el artista', () {
    expect(RiffLogic.mixArtists('Soda Stereo', const [RiffLink('The Police', ''), RiffLink('The Cure', '')]),
        ['The Police', 'The Cure', 'Soda Stereo']);
    expect(RiffLogic.mixArtists('Soda Stereo', const []), isEmpty);
    expect(RiffLogic.source('Soda Stereo', 'de raíces'), 'Árbol del riff · Soda Stereo (de raíces)');
  });

  test('carga el árbol, regenera y arma el mix', () async {
    c.listen(riffTreeProvider('Soda Stereo'), (_, __) {});
    final t = await c.read(riffTreeProvider('Soda Stereo').future);
    expect(t.roots.single.artist, 'The Police');
    final act = c.read(riffActionsProvider);
    await act.regenerate('Soda Stereo');
    await c.read(riffTreeProvider('Soda Stereo').future);
    expect(fake.forgotten, ['Soda Stereo']);
    expect(fake.asked, 2);
    final songs = await act.mix('Soda Stereo', t.heirs);
    expect(fake.mixed, ['Zoé', 'Soda Stereo']);
    await act.play(songs);
    expect(fake.played, songs);
    expect(await act.mix('Soda Stereo', const []), isEmpty);
  });
}
