import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/prep_repository.dart';
import '../../models/song.dart';

export '../../data/repositories/prep_repository.dart'
    show
        PrepRepository,
        SetlistBet,
        BetScore,
        Concert,
        SetlistResult,
        SetlistSong;

/// Qué concierto se prepara (una pantalla por banda y fecha).
class PrepArgs {
  final String band;
  final DateTime? date;
  final String city, venue, time;
  const PrepArgs(this.band,
      {this.date, this.city = '', this.venue = '', this.time = ''});

  @override
  bool operator ==(Object other) =>
      other is PrepArgs &&
      other.band == band &&
      other.date == date &&
      other.city == city &&
      other.venue == venue &&
      other.time == time;

  @override
  int get hashCode => Object.hash(band, date, city, venue, time);
}

/// Foto de «Prepárate».
class PrepState {
  final bool loading;
  final SetlistResult? result;

  /// Canciones que ya te sabes (en minúsculas).
  final Set<String> known;
  final SetlistBet? bet;
  final BetScore? score;

  /// Setlist real (null = sin revisar; vacío = aún no está).
  final List<String>? actual;
  final bool checking;
  final bool stamped;
  final List<(String, SetlistBet)> friends;

  const PrepState({
    this.loading = true,
    this.result,
    this.known = const {},
    this.bet,
    this.score,
    this.actual,
    this.checking = false,
    this.stamped = false,
    this.friends = const [],
  });

  PrepState copyWith({
    bool? loading,
    SetlistResult? result,
    Set<String>? known,
    SetlistBet? bet,
    BetScore? Function()? score,
    List<String>? Function()? actual,
    bool? checking,
    bool? stamped,
    List<(String, SetlistBet)>? friends,
  }) =>
      PrepState(
        loading: loading ?? this.loading,
        result: result ?? this.result,
        known: known ?? this.known,
        bet: bet ?? this.bet,
        score: score != null ? score() : this.score,
        actual: actual != null ? actual() : this.actual,
        checking: checking ?? this.checking,
        stamped: stamped ?? this.stamped,
        friends: friends ?? this.friends,
      );
}

/// ViewModel de «Prepárate»: setlist probable, las que te sabes, la
/// quiniela, los amigos y el pasaporte.
class PrepViewModel extends Notifier<PrepState> {
  PrepViewModel(this.args);
  final PrepArgs args;

  /// Se guarda al crear: sigue sirviendo si la pantalla se cierra a mitad
  /// de una carga.
  late PrepRepository _repo;
  PrepRepository get repo => _repo;

  @override
  PrepState build() {
    _repo = ref.watch(prepRepositoryProvider);
    unawaited(Future<void>.microtask(load));
    return const PrepState();
  }

  Future<void> load() async {
    // Se pudo cerrar la pantalla antes de empezar a cargar.
    if (!ref.mounted) return;
    state = state.copyWith(loading: true);
    final r = await repo.probable(args.band);
    final known = await repo.mastered(args.band, r.songs);
    final d = args.date;
    final bet = d == null ? null : await repo.bet(args.band, d);
    final stamped = d != null && await repo.stamped(args.band, d);
    final friends = d == null
        ? const <(String, SetlistBet)>[]
        : await repo.friends(args.band, d);
    if (!ref.mounted) return;
    state = PrepState(
      loading: false,
      result: r,
      known: known,
      bet: bet,
      stamped: stamped,
      friends: friends,
    );
  }

  List<Song> songs() => repo.toSongs(args.band, state.result?.songs ?? const []);

  Future<void> toggleKnown(String title) async {
    final k = title.toLowerCase();
    final v = !state.known.contains(k);
    await repo.setMarked(args.band, title, v);
    if (!ref.mounted) return;
    final s = {...state.known};
    v ? s.add(k) : s.remove(k);
    state = state.copyWith(known: s);
  }

  Future<void> saveBet(String opener, String closer, List<String> picks) async {
    final d = args.date;
    if (d == null) return;
    final b = SetlistBet(
        opener, closer, picks, DateTime.now().millisecondsSinceEpoch);
    await repo.saveBet(args.band, d, b);
    if (ref.mounted) state = state.copyWith(bet: b);
  }

  /// Después del concierto: setlist real y puntaje.
  Future<void> check() async {
    final d = args.date;
    if (d == null) return;
    state = state.copyWith(checking: true);
    final actual = await repo.actualSetlist(args.band, d, args.city);
    if (!ref.mounted) return;
    final bet = state.bet;
    state = state.copyWith(
      checking: false,
      actual: () => actual,
      score: () => (actual != null && actual.isNotEmpty && bet != null)
          ? repo.score(bet, actual)
          : null,
    );
  }

  /// Sella el concierto en el pasaporte.
  Future<bool> stamp() async {
    final d = args.date;
    if (d == null) return false;
    await repo.stamp(Stamp(args.band, args.venue, args.city, repo.day(d),
        state.actual?.length ?? 0, state.score?.points ?? -1));
    if (ref.mounted) state = state.copyWith(stamped: true);
    return true;
  }

  /// Agrega la quiniela de un amigo desde su mensaje o código. false si el
  /// código no es válido.
  Future<bool> addFriend(String code) async {
    final d = args.date;
    if (d == null) return false;
    final f = repo.parseCode(code);
    if (f == null) return false;
    await repo.addFriend(args.band, d, f.$1, f.$2);
    final friends = await repo.friends(args.band, d);
    if (ref.mounted) state = state.copyWith(friends: friends);
    return true;
  }

  String betCode(String name) =>
      repo.betCode(state.bet!, name, args.band, args.date);

  /// Puntos de todos (tú y tus amigos) con el setlist real, de mayor a menor.
  List<(String, int)> ranking() {
    final a = state.actual;
    if (a == null || a.isEmpty) return const [];
    return [
      if (state.bet != null) ('Tú', repo.score(state.bet!, a).points),
      for (final f in state.friends) (f.$1, repo.score(f.$2, a).points),
    ]..sort((x, y) => y.$2.compareTo(x.$2));
  }

  /// «Faltan 3 días», «Mañana», «Hoy, 8:00 p. m.» o '' si ya pasó.
  static String countdown(DateTime? date, String time, DateTime now) {
    if (date == null) return '';
    final days = DateTime(date.year, date.month, date.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    if (days < 0) return '';
    if (days == 0) return time.isEmpty ? 'Hoy es el concierto' : 'Hoy, $time';
    return days == 1 ? 'Mañana' : 'Faltan $days días';
  }

  /// Días hasta el concierto (negativo si ya pasó; null sin fecha).
  static int? daysUntil(DateTime? date, DateTime now) => date == null
      ? null
      : DateTime(date.year, date.month, date.day)
          .difference(DateTime(now.year, now.month, now.day))
          .inDays;
}

final prepViewModelProvider = NotifierProvider.autoDispose
    .family<PrepViewModel, PrepState, PrepArgs>(PrepViewModel.new);
