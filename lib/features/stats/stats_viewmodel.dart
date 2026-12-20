import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/stats_repository.dart';
import '../../models/song.dart';

export '../../data/repositories/stats_repository.dart'
    show StatsRepository, PlayEntry, CountItem, statsRepositoryProvider;

const List<String> kMonthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Resumen de un mes (o de un año) para la tarjeta para compartir.
@immutable
class MonthSummary {
  final String month;
  final int plays;
  final List<CountItem> artists;
  final List<CountItem> songs;
  final int hours;
  const MonthSummary(this.month, this.plays, this.artists, this.songs, this.hours);

  /// Un año («2026») y no un mes.
  bool get isYear => RegExp(r'^\d{4}$').hasMatch(month);

  static MonthSummary _of(String name, List<PlayEntry> l, StatsRepository r) =>
      MonthSummary(name, l.length, r.topArtists(l, n: 5), r.topSongs(l, n: 3),
          (l.length * 3.5 / 60).round());

  static List<PlayEntry> _between(List<PlayEntry> all, DateTime a, DateTime b) {
    final s = a.millisecondsSinceEpoch ~/ 1000, e = b.millisecondsSinceEpoch ~/ 1000;
    return [for (final p in all) if (p.ts >= s && p.ts < e) p];
  }

  /// «Tu año en rock»: en diciembre, el año en curso; en enero, el que
  /// terminó. El resto del año no aparece (ni con menos de 30 escuchas).
  static MonthSummary? year(DateTime now, List<PlayEntry> all, StatsRepository r) {
    final int y;
    if (now.month == 12) {
      y = now.year;
    } else if (now.month == 1) {
      y = now.year - 1;
    } else {
      return null;
    }
    final l = _between(all, DateTime(y), DateTime(y + 1));
    return l.length < 30 ? null : _of('$y', l, r);
  }

  /// El mes anterior (con al menos 10 escuchas).
  static MonthSummary? previous(DateTime now, List<PlayEntry> all, StatsRepository r) {
    final start = DateTime(now.year, now.month - 1);
    final l = _between(all, start, DateTime(now.year, now.month));
    return l.length < 10 ? null : _of(kMonthNames[start.month - 1], l, r);
  }
}

/// Tarjetas «Tu año» y «Tu mes» (null si no aplica).
final summariesProvider =
    FutureProvider.autoDispose<({MonthSummary? year, MonthSummary? month})>((ref) async {
  final r = ref.watch(statsRepositoryProvider);
  final now = r.now();
  final all = await r.plays();
  return (year: MonthSummary.year(now, all, r), month: MonthSummary.previous(now, all, r));
});

class StatsLogic {
  StatsLogic._();

  static const ranges = ['Semana', 'Mes', 'Siempre'];
  static const rangeText = ['esta semana', 'este mes', 'desde siempre'];
  static int? days(int range) => range == 0 ? 7 : (range == 1 ? 30 : null);

  /// De día o de noche (vacío con menos de 10 escuchas).
  static String pattern(List<PlayEntry> plays) {
    if (plays.length < 10) return '';
    var night = 0;
    for (final p in plays) {
      final h = DateTime.fromMillisecondsSinceEpoch(p.ts * 1000).hour;
      if (h >= 20 || h < 6) night++;
    }
    final pct = (night * 100 / plays.length).round();
    if (pct >= 60) return 'Escuchas sobre todo de noche ($pct\u00A0%).';
    if (pct <= 30) return 'Escuchas sobre todo de día (${100 - pct}\u00A0%).';
    return 'Escuchas a lo largo de todo el día.';
  }

  static Song song(PlayEntry p) {
    final s = Song(
        title: p.title, artist: p.artist, image: p.image, query: '${p.artist} ${p.title}');
    return p.videoId.isEmpty ? s : s.withVideoId(p.videoId);
  }
}

@immutable
class StatsState {
  final int range; // 0 semana, 1 mes, 2 siempre
  final List<PlayEntry> plays;
  final bool loading;
  final bool learn;
  final List<CountItem> artists;
  final List<CountItem> songs;
  const StatsState({
    this.range = 0,
    this.plays = const [],
    this.loading = true,
    this.learn = true,
    this.artists = const [],
    this.songs = const [],
  });

  String get pattern => StatsLogic.pattern(plays);
  String get countText =>
      '${plays.length == 1 ? 'escucha' : 'escuchas'} ${StatsLogic.rangeText[range]}';

  StatsState copyWith(
          {int? range,
          List<PlayEntry>? plays,
          bool? loading,
          bool? learn,
          List<CountItem>? artists,
          List<CountItem>? songs}) =>
      StatsState(
        range: range ?? this.range,
        plays: plays ?? this.plays,
        loading: loading ?? this.loading,
        learn: learn ?? this.learn,
        artists: artists ?? this.artists,
        songs: songs ?? this.songs,
      );
}

class StatsViewModel extends Notifier<StatsState> {
  StatsRepository get _repo => ref.read(statsRepositoryProvider);
  int _gen = 0;

  @override
  StatsState build() {
    ref.watch(statsRepositoryProvider);
    unawaited(_load());
    return const StatsState();
  }

  Future<void> _load() async {
    final g = ++_gen;
    final learn = await _repo.learn();
    final p = await _repo.plays(days: StatsLogic.days(state.range));
    // Si el usuario cambió de período mientras cargaba, gana el último.
    if (!ref.mounted || g != _gen) return;
    state = state.copyWith(
      plays: p,
      loading: false,
      learn: learn,
      artists: _repo.topArtists(p),
      songs: _repo.topSongs(p),
    );
  }

  Future<void> setRange(int r) {
    state = state.copyWith(range: r, loading: true);
    return _load();
  }

  Future<void> setLearn(bool v) async {
    state = state.copyWith(learn: v);
    await _repo.setLearn(v);
  }

  /// «Borrar lo aprendido»: el registro de escuchas (no favoritos ni listas).
  Future<void> clear() async {
    await _repo.clear();
    if (!ref.mounted) return;
    ref.invalidate(summariesProvider);
    state = state.copyWith(loading: true);
    await _load();
  }
}

final statsViewModelProvider =
    NotifierProvider.autoDispose<StatsViewModel, StatsState>(StatsViewModel.new);
