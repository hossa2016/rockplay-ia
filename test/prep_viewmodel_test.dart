import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/prep_repository.dart';
import 'package:rockplay/features/prep/prep_viewmodel.dart';
import 'package:rockplay/services/concert_night.dart';

class _FakePrep extends Fake implements PrepRepository {
  final Set<String> marked = {};
  SetlistBet? saved;
  final List<(String, SetlistBet)> fr = [];
  Stamp? lastStamp;
  List<String>? real = ['Go With the Flow', 'No One Knows', 'A Song'];

  @override
  Future<SetlistResult> probable(String band) async => const SetlistResult(
      [SetlistSong('No One Knows', 9), SetlistSong('Go With the Flow', 8)], 10);
  @override
  Future<Set<String>> mastered(String band, List<SetlistSong> songs) async =>
      {'no one knows'};
  @override
  Future<void> setMarked(String band, String title, bool v) async =>
      v ? marked.add(title) : marked.remove(title);
  @override
  Future<SetlistBet?> bet(String band, DateTime date) async => saved;
  @override
  Future<void> saveBet(String band, DateTime date, SetlistBet b) async =>
      saved = b;
  @override
  Future<bool> stamped(String band, DateTime date) async => false;
  @override
  Future<List<(String, SetlistBet)>> friends(String band, DateTime date) async =>
      [...fr];
  @override
  Future<List<String>?> actualSetlist(
          String band, DateTime date, String city) async =>
      real;
  @override
  BetScore score(SetlistBet b, List<String> actual) =>
      ConcertNight.score(b, actual);
  @override
  String day(DateTime d) => '2027-03-10';
  @override
  Future<void> stamp(Stamp s) async => lastStamp = s;
  @override
  (String, SetlistBet)? parseCode(String code) => code == 'RP1.bueno'
      ? ('Ana', const SetlistBet('A Song', 'A Song', [], 0))
      : null;
  @override
  Future<void> addFriend(
          String band, DateTime date, String name, SetlistBet b) async =>
      fr.add((name, b));
}

void main() {
  const args = PrepArgs('Queens of the Stone Age',
      date: null, city: 'Bogotá', venue: 'Movistar Arena');
  final withDate = PrepArgs('Queens of the Stone Age',
      date: DateTime(2027, 3, 10), city: 'Bogotá', venue: 'Movistar Arena');
  late _FakePrep fake;
  late ProviderContainer c;
  PrepViewModel vm(PrepArgs a) => c.read(prepViewModelProvider(a).notifier);
  PrepState st(PrepArgs a) => c.read(prepViewModelProvider(a));

  setUp(() {
    fake = _FakePrep();
    c = ProviderContainer(
        overrides: [prepRepositoryProvider.overrideWithValue(fake)]);
    c.listen(prepViewModelProvider(args), (_, __) {});
    c.listen(prepViewModelProvider(withDate), (_, __) {});
  });
  tearDown(() => c.dispose());

  Future<void> loaded() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  test('carga el setlist probable y las que ya te sabes', () async {
    await loaded();
    expect(st(args).loading, isFalse);
    expect(st(args).result!.songs.length, 2);
    expect(st(args).known, {'no one knows'});
    await vm(args).toggleKnown('Go With the Flow');
    expect(st(args).known, contains('go with the flow'));
    expect(fake.marked, {'Go With the Flow'});
  });

  test('quiniela, setlist real, puntaje y ranking con amigos', () async {
    await loaded();
    await vm(withDate).saveBet('Go With the Flow', 'A Song', ['No One Knows']);
    expect(fake.saved!.opener, 'Go With the Flow');
    expect(await vm(withDate).addFriend('RP1.malo'), isFalse);
    expect(await vm(withDate).addFriend('RP1.bueno'), isTrue);
    expect(st(withDate).friends.single.$1, 'Ana');
    await vm(withDate).check();
    expect(st(withDate).actual!.length, 3);
    expect(st(withDate).score!.points, 3 + 3 + 1);
    final r = vm(withDate).ranking();
    expect(r.first, ('Tú', 7));
    expect(r.last.$1, 'Ana');
  });

  test('sellar el pasaporte con lo que sonó', () async {
    await loaded();
    await vm(withDate).check();
    expect(await vm(withDate).stamp(), isTrue);
    expect(fake.lastStamp!.venue, 'Movistar Arena');
    expect(fake.lastStamp!.songs, 3);
    expect(st(withDate).stamped, isTrue);
  });

  test('cuenta regresiva', () {
    final now = DateTime(2027, 3, 7, 20);
    expect(PrepViewModel.countdown(DateTime(2027, 3, 10), '', now), 'Faltan 3 días');
    expect(PrepViewModel.countdown(DateTime(2027, 3, 8), '', now), 'Mañana');
    expect(PrepViewModel.countdown(DateTime(2027, 3, 7), '8:00 p. m.', now),
        'Hoy, 8:00 p. m.');
    expect(PrepViewModel.countdown(DateTime(2027, 3, 1), '', now), '');
    expect(PrepViewModel.daysUntil(null, now), isNull);
  });
}
