import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/ai_settings.dart';
import '../../services/music_mode.dart';
import '../../services/stats_service.dart';

export '../../services/stats_service.dart' show PlayEntry, CountItem;

/// «Tus números»: lo escuchado, los más escuchados y «Aprender de lo que
/// escucho».
abstract interface class StatsRepository {
  /// Escuchas de los últimos [days] días (todas si es null).
  Future<List<PlayEntry>> plays({int? days});
  Future<void> clear();

  List<CountItem> topArtists(List<PlayEntry> plays, {int n = 10});

  /// Versiones de la misma canción cuentan como una.
  List<CountItem> topSongs(List<PlayEntry> plays, {int n = 10});

  Future<bool> learn();
  Future<void> setLearn(bool v);

  /// Modo general (Pulso) o rock: cambia los textos de la tarjeta.
  bool get general;
  DateTime now();
}

class AppStatsRepository implements StatsRepository {
  const AppStatsRepository();

  @override
  Future<List<PlayEntry>> plays({int? days}) =>
      StatsService.instance.plays(days: days);

  @override
  Future<void> clear() => StatsService.instance.clear();

  @override
  List<CountItem> topArtists(List<PlayEntry> plays, {int n = 10}) =>
      StatsService.topArtists(plays, n: n);

  @override
  List<CountItem> topSongs(List<PlayEntry> plays, {int n = 10}) =>
      StatsService.topSongs(plays, n: n);

  @override
  Future<bool> learn() async {
    await AiSettings.instance.load();
    return AiSettings.instance.learn;
  }

  @override
  Future<void> setLearn(bool v) async {
    AiSettings.instance.learn = v;
    await AiSettings.instance.save();
  }

  @override
  bool get general => MusicModeService.general;

  @override
  DateTime now() => DateTime.now();
}

final statsRepositoryProvider =
    Provider<StatsRepository>((ref) => const AppStatsRepository());
