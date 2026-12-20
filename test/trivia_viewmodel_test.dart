import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/trivia/trivia_viewmodel.dart';

const _r1 = TriviaRound('Soda Stereo', 'u1', ['Signos', 'Prófugos', 'Té para tres'], 0);
const _r2 = TriviaRound('Caifanes', 'u2', ['Afuera', 'La negra Tomasa', 'Viento'], 1);

class _FakeTrivia implements TriviaRepository {
  Map<String, dynamic> st = {};
  bool? askedDaily;
  int? savedScore;
  TriviaRound? queued;
  @override
  Future<List<TriviaRound>> build({required bool daily}) async {
    askedDaily = daily;
    return const [_r1, _r2];
  }

  @override
  Future<Map<String, dynamic>> stats() async => st;
  @override
  Future<Map<String, dynamic>> saveDaily(int score) async {
    savedScore = score;
    return st = {'day': today(), 'streak': 4, 'best': 2};
  }

  @override
  String today() => '2026-12-20';
  @override
  bool pauseMain() => false;
  @override
  void resumeMain() {}
  @override
  void queueNext(TriviaRound r) => queued = r;
  @override
  void warn(Object e) {}
}

void main() {
  late _FakeTrivia fake;
  late ProviderContainer c;
  TriviaViewModel vm() => c.read(triviaViewModelProvider.notifier);
  TriviaState st() => c.read(triviaViewModelProvider);

  setUp(() {
    fake = _FakeTrivia();
    c = ProviderContainer(overrides: [triviaRepositoryProvider.overrideWithValue(fake)]);
    c.listen(triviaViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('reto del día: acierta, falla, guarda la racha', () async {
    await vm().start(daily: true);
    expect(fake.askedDaily, isTrue);
    expect(st().header, 'RIFF DEL DÍA · 1 de 2');
    expect(await vm().pick(0), isTrue);
    expect(await vm().pick(2), isFalse); // ya eligió: no cuenta
    vm().queueNext();
    expect(fake.queued, _r1);
    vm().next();
    expect(await vm().pick(0), isFalse);
    expect(fake.savedScore, 1);
    expect(st().playedToday, isTrue);
    expect(st().streak, 4);
    expect(st().grid, '🟩🟥');
    vm().next();
    expect(st().finished, isTrue);
    expect(st().verdict, 'Toca escuchar más esos discos.');
  });

  test('si ya jugó hoy, pasa a práctica y no guarda racha', () async {
    fake.st = {'day': '2026-12-20', 'streak': 3};
    await vm().start(daily: true);
    expect(fake.askedDaily, isFalse);
    expect(st().daily, isFalse);
    expect(st().header, 'PRÁCTICA · 1 de 2');
    await vm().pick(0);
    vm().next();
    await vm().pick(1);
    expect(fake.savedScore, isNull);
    vm().next();
    expect(st().verdict, '¡Oído absoluto de rockero!');
  });
}
