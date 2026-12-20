import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/live_repository.dart';

export '../../data/repositories/live_repository.dart'
    show
        LiveRepository,
        Stamp,
        CountItem,
        Discography,
        ShelfAlbum,
        liveRepositoryProvider;

/// Lo que se comparte en la tarjeta (título, líneas y texto del mensaje).
typedef LiveCard = ({String kicker, String title, List<String> lines, String text});

/// Reglas puras del pasaporte de conciertos.
class PassportLogic {
  PassportLogic._();

  static const _months = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  /// «2026-03-07» → «7 mar 2026».
  static String pretty(String d) {
    final p = d.split('-');
    if (p.length != 3) return d;
    final m = int.tryParse(p[1]) ?? 0;
    return '${int.tryParse(p[2]) ?? p[2]} ${m > 0 && m < 13 ? _months[m] : p[1]} ${p[0]}';
  }

  static int bands(List<Stamp> l) => {for (final s in l) s.band.toLowerCase()}.length;

  static int venues(List<Stamp> l) =>
      ({for (final s in l) s.venue.toLowerCase()}..remove('')).length;

  static String summary(List<Stamp> l) =>
      '${l.length} conciertos · ${bands(l)} bandas · ${venues(l)} lugares';

  /// Fecha, lugar y ciudad del sello.
  static String where(Stamp s) =>
      [pretty(s.date), s.venue, s.city].where((e) => e.isNotEmpty).join(' · ');

  /// Canciones y puntos de la quiniela (vacío si no hay ninguno).
  static String extra(Stamp s) => [
        if (s.songs > 0) '${s.songs} canciones',
        if (s.points >= 0) 'quiniela: ${s.points} pts',
      ].join(' · ');

  static LiveCard card(List<Stamp> l) => (
        kicker: 'Mi pasaporte de conciertos',
        title: '${l.length} conciertos · ${bands(l)} bandas',
        lines: [
          for (final s in l.take(6))
            '${s.band} · ${pretty(s.date)}${s.venue.isNotEmpty ? ' · ${s.venue}' : ''}',
        ],
        text: 'Mi pasaporte de conciertos: ${l.length} conciertos, '
            '${bands(l)} bandas. Con RockPlay IA.',
      );
}

final passportProvider = FutureProvider.autoDispose<List<Stamp>>(
    (ref) => ref.watch(liveRepositoryProvider).passport());

/// «Tu año en vivo»: los conciertos del año y lo que más sonó.
@immutable
class YearLive {
  final int year;
  final List<Stamp> stamps;
  final List<CountItem> top;
  final int plays;
  const YearLive(this.year, this.stamps, this.top, this.plays);

  int get points =>
      stamps.where((s) => s.points > 0).fold(0, (a, s) => a + s.points);

  List<String> get cities =>
      {for (final s in stamps) if (s.city.isNotEmpty) s.city}.toList();

  static String subtitle(Stamp s) =>
      [s.date, if (s.venue.isNotEmpty) s.venue, if (s.city.isNotEmpty) s.city]
          .join(' · ');

  LiveCard get card => (
        kicker: 'MI AÑO EN VIVO · $year',
        title: '${stamps.length} ${stamps.length == 1 ? 'concierto' : 'conciertos'}',
        lines: [
          for (final s in stamps.take(6))
            '• ${s.band}${s.city.isEmpty ? '' : ' · ${s.city}'}',
          if (stamps.length > 6) '…y ${stamps.length - 6} más',
          if (points > 0) 'Puntos de quiniela: $points',
          if (top.isNotEmpty)
            'Lo que más sonó: ${top.take(3).map((c) => c.name).join(', ')}',
        ],
        text: 'Mi $year en vivo según RockPlay IA: ${stamps.length} conciertos'
            '${top.isEmpty ? '' : ' y en repetición ${top.first.name}'}.',
      );
}

final yearLiveProvider = FutureProvider.autoDispose<YearLive>((ref) async {
  final repo = ref.watch(liveRepositoryProvider);
  final year = repo.now().year;
  final all = await repo.passport();
  final mine = all.where((s) => s.date.startsWith('$year')).toList();
  final heard = await repo.listenedSince(DateTime(year));
  return YearLive(year, mine, heard.top, heard.plays);
});

/// Bitácora de discos: la estantería (discos completos), las insignias y
/// el avance de cada discografía.
@immutable
class RecordShelf {
  final List<Discography> discographies;
  final List<String> badges;
  const RecordShelf(this.discographies, this.badges);

  List<ShelfAlbum> get shelf =>
      discographies.expand((x) => x.albums).where((a) => a.complete).toList();

  String get title =>
      'Estantería: ${shelf.length} ${shelf.length == 1 ? 'disco completo' : 'discos completos'}';

  static String header(Discography x) =>
      '${x.artist} · ${(x.pct * 100).round()} % de la discografía';

  static String albumName(ShelfAlbum a) =>
      '${a.title}${a.year != null ? ' (${a.year})' : ''}';
}

final recordShelfProvider = FutureProvider.autoDispose<RecordShelf>((ref) async {
  final repo = ref.watch(liveRepositoryProvider);
  final d = await repo.discographies();
  return RecordShelf(d, repo.badges(d));
});
