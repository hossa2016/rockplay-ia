import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/concert_night.dart';
import '../../services/record_log.dart';
import '../../services/stats_service.dart';

export '../../services/concert_night.dart' show Stamp;
export '../../services/stats_service.dart' show CountItem;
export '../../services/record_log.dart' show Discography, ShelfAlbum;

/// Lo que el pasaporte de conciertos, «Tu año en vivo» y la bitácora de
/// discos necesitan.
abstract interface class LiveRepository {
  /// Los sellos del pasaporte, del más reciente al más viejo.
  Future<List<Stamp>> passport();

  /// Lo más escuchado desde [since]: los [n] artistas y cuántas canciones.
  Future<({List<CountItem> top, int plays})> listenedSince(DateTime since,
      {int n = 5});

  DateTime now();

  /// Tus discografías con lo escuchado de cada disco (red y caché).
  Future<List<Discography>> discographies();

  /// Insignias que ganaste con esas discografías.
  List<String> badges(List<Discography> d);
}

class AppLiveRepository implements LiveRepository {
  const AppLiveRepository();

  @override
  Future<List<Stamp>> passport() => ConcertNight.passport();

  @override
  Future<({List<CountItem> top, int plays})> listenedSince(DateTime since,
      {int n = 5}) async {
    final days = now().difference(since).inDays + 1;
    final plays = await StatsService.instance.plays(days: days);
    return (top: StatsService.topArtists(plays, n: n), plays: plays.length);
  }

  @override
  DateTime now() => DateTime.now();

  @override
  Future<List<Discography>> discographies() => RecordLog.build();

  @override
  List<String> badges(List<Discography> d) => RecordLog.badges(d);
}

final liveRepositoryProvider =
    Provider<LiveRepository>((ref) => const AppLiveRepository());
