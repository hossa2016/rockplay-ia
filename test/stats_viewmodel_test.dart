import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/stats/stats_viewmodel.dart';

int _ts(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
PlayEntry _p(DateTime d, [String a = 'Soda Stereo', String t = 'Persiana americana']) =>
    PlayEntry(_ts(d), a, t, '', '');

class _FakeStats implements StatsRepository {
  DateTime today = DateTime(2026, 12, 20);
  List<PlayEntry> all = [];
  final asked = <int?>[];
  bool learning = true;
  bool cleared = false;

  @override
  Future<List<PlayEntry>> plays({int? days}) async {
    asked.add(days);
    return all;
  }

  @override
  Future<void> clear() async {
    cleared = true;
    all = [];
  }

  @override
  List<CountItem> topArtists(List<PlayEntry> plays, {int n = 10}) =>
      plays.isEmpty ? const [] : [CountItem(plays.first.artist, plays.length)];
  @override
  List<CountItem> topSongs(List<PlayEntry> plays, {int n = 10}) =>
      plays.isEmpty ? const [] : [CountItem(plays.first.title, plays.length, plays.first)];
  @override
  Future<bool> learn() async => learning;
  @override
  Future<void> setLearn(bool v) async => learning = v;
  @override
  bool get general => false;
  @override
  DateTime now() => today;
}

void main() {
  late _FakeStats fake;
  late ProviderContainer c;
  setUp(() {
    fake = _FakeStats();
    c = ProviderContainer(overrides: [statsRepositoryProvider.overrideWithValue(fake)]);
  });
  tearDown(() => c.dispose());

  test('«Tu mes»: el mes anterior con al menos 10 escuchas', () {
    final nov = [for (var i = 0; i < 12; i++) _p(DateTime(2026, 11, 1 + i, 12))];
    final dec = [_p(DateTime(2026, 12, 2))];
    final m = MonthSummary.previous(DateTime(2026, 12, 20), [...nov, ...dec], fake)!;
    expect(m.month, 'noviembre');
    expect(m.plays, 12);
    expect(m.hours, 1); // 12 × 3,5 min ≈ 0,7 h
    expect(m.isYear, isFalse);
    expect(MonthSummary.previous(DateTime(2026, 12, 20), nov.take(9).toList(), fake), isNull);
    // En enero, el anterior es diciembre del año pasado.
    final d = [for (var i = 0; i < 10; i++) _p(DateTime(2025, 12, 1 + i))];
    expect(MonthSummary.previous(DateTime(2026, 1, 5), d, fake)!.month, 'diciembre');
  });

  test('«Tu año»: solo en diciembre (este año) y enero (el que terminó)', () {
    final y26 = [for (var i = 0; i < 30; i++) _p(DateTime(2026, 3, 1 + i % 28))];
    expect(MonthSummary.year(DateTime(2026, 12, 1), y26, fake)!.month, '2026');
    expect(MonthSummary.year(DateTime(2027, 1, 3), y26, fake)!.isYear, isTrue);
    expect(MonthSummary.year(DateTime(2026, 6, 1), y26, fake), isNull);
    expect(MonthSummary.year(DateTime(2026, 12, 1), y26.take(29).toList(), fake), isNull);
  });

  test('de día o de noche', () {
    final night = [for (var i = 0; i < 10; i++) _p(DateTime(2026, 12, 1, 22))];
    final day = [for (var i = 0; i < 10; i++) _p(DateTime(2026, 12, 1, 10))];
    expect(StatsLogic.pattern(night), 'Escuchas sobre todo de noche (100\u00A0%).');
    expect(StatsLogic.pattern(day), 'Escuchas sobre todo de día (100\u00A0%).');
    expect(StatsLogic.pattern(night.take(9).toList()), '');
  });

  test('carga por semana, cambia de período, aprende y borra', () async {
    fake.all = [_p(DateTime(2026, 12, 19)), _p(DateTime(2026, 12, 18))];
    c.listen(statsViewModelProvider, (_, __) {});
    await Future<void>.delayed(Duration.zero);
    var s = c.read(statsViewModelProvider);
    expect(s.loading, isFalse);
    expect(s.countText, 'escuchas esta semana');
    expect(s.artists.single.count, 2);
    await c.read(statsViewModelProvider.notifier).setRange(2);
    expect(fake.asked, [7, null]);
    expect(c.read(statsViewModelProvider).countText, 'escuchas desde siempre');
    await c.read(statsViewModelProvider.notifier).setLearn(false);
    expect(fake.learning, isFalse);
    await c.read(statsViewModelProvider.notifier).clear();
    s = c.read(statsViewModelProvider);
    expect(fake.cleared, isTrue);
    expect(s.plays, isEmpty);
    expect(s.learn, isFalse);
  });
}
