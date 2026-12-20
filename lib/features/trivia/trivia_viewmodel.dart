import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/trivia_repository.dart';

export '../../data/repositories/trivia_repository.dart'
    show TriviaRepository, TriviaRound, triviaRepositoryProvider;

/// Estado de una partida.
@immutable
class TriviaState {
  final bool loading;
  final bool daily;
  final bool playedToday;
  final List<TriviaRound> rounds;
  final int index;
  final int score;
  final int? picked;
  final List<bool> hits;
  final Map<String, dynamic> stats;
  const TriviaState({
    this.loading = true,
    this.daily = true,
    this.playedToday = false,
    this.rounds = const [],
    this.index = 0,
    this.score = 0,
    this.picked,
    this.hits = const [],
    this.stats = const {},
  });

  bool get finished => rounds.isNotEmpty && index >= rounds.length;
  TriviaRound? get round => index < rounds.length ? rounds[index] : null;
  bool get last => index == rounds.length - 1;
  int get streak => (stats['streak'] as int?) ?? 0;
  int get best => (stats['best'] as int?) ?? 0;

  String get header => '${daily ? 'RIFF DEL DÍA' : 'PRÁCTICA'} · ${index + 1} de ${rounds.length}';

  String get verdict => score == rounds.length
      ? '¡Oído absoluto de rockero!'
      : score >= 3
          ? 'Bien ahí: conoces tus discos.'
          : 'Toca escuchar más esos discos.';

  /// Cuadrícula para compartir: 🟩 acierto, 🟥 fallo.
  String get grid => hits.map((h) => h ? '🟩' : '🟥').join();

  TriviaState copyWith({
    bool? loading,
    bool? daily,
    bool? playedToday,
    List<TriviaRound>? rounds,
    int? index,
    int? score,
    int? Function()? picked,
    List<bool>? hits,
    Map<String, dynamic>? stats,
  }) =>
      TriviaState(
        loading: loading ?? this.loading,
        daily: daily ?? this.daily,
        playedToday: playedToday ?? this.playedToday,
        rounds: rounds ?? this.rounds,
        index: index ?? this.index,
        score: score ?? this.score,
        picked: picked != null ? picked() : this.picked,
        hits: hits ?? this.hits,
        stats: stats ?? this.stats,
      );
}

class TriviaViewModel extends Notifier<TriviaState> {
  TriviaRepository get _repo => ref.read(triviaRepositoryProvider);

  @override
  TriviaState build() {
    ref.watch(triviaRepositoryProvider);
    return const TriviaState();
  }

  /// Empieza una partida. Si ya jugó el reto de hoy, pasa a práctica.
  Future<void> start({required bool daily}) async {
    state = TriviaState(daily: daily, stats: state.stats);
    final stats = await _repo.stats();
    final playedToday = stats['day'] == _repo.today();
    final d = daily && !playedToday;
    final r = await _repo.build(daily: d);
    if (!ref.mounted) return;
    state = state.copyWith(
        loading: false, daily: d, playedToday: playedToday, rounds: r, stats: stats);
  }

  /// Elige una respuesta; true si acertó. Al terminar el reto diario,
  /// guarda la racha.
  Future<bool> pick(int k) async {
    final r = state.round;
    if (state.picked != null || r == null) return false;
    final ok = k == r.answer;
    state = state.copyWith(
      picked: () => k,
      hits: [...state.hits, ok],
      score: state.score + (ok ? 1 : 0),
    );
    if (state.last && state.daily) {
      final s = await _repo.saveDaily(state.score);
      if (ref.mounted) state = state.copyWith(stats: s, playedToday: true);
    }
    return ok;
  }

  /// Siguiente ronda (o el final si era la última).
  void next() => state = state.copyWith(index: state.index + 1, picked: () => null);

  void queueNext() {
    final r = state.round;
    if (r != null) _repo.queueNext(r);
  }
}

final triviaViewModelProvider =
    NotifierProvider.autoDispose<TriviaViewModel, TriviaState>(TriviaViewModel.new);
