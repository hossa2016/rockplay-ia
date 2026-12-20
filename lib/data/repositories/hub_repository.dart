import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/concert_service.dart';
import '../../services/live_mix.dart';
import '../../services/playback_service.dart';
import '../../services/playback_ui.dart';
import '../../services/radar_service.dart';
import '../../services/station_voice.dart';

export '../../services/concert_service.dart' show Concert;

/// Lo que los menús «En vivo», «Aprender» y «Laboratorio» necesitan.
abstract interface class HubRepository {
  /// Conciertos de tus bandas que el radar encontró.
  Future<List<Concert>> myConcerts();

  /// El locutor cuenta la agenda de los próximos 4 días.
  Future<void> sayWeekend();

  /// Versiones en concierto de tus bandas.
  Future<List<Song>> liveMix();
  Future<void> play(List<Song> songs);

  /// Lo que suena ahora (null si nada).
  Song? current();
  DateTime now();
}

class AppHubRepository implements HubRepository {
  const AppHubRepository();

  @override
  Future<List<Concert>> myConcerts() async {
    try {
      return [for (final x in await RadarService.instance.matches()) x.$1];
    } catch (e) {
      AppLog.w('hubs', e);
      return const [];
    }
  }

  @override
  Future<void> sayWeekend() => StationVoice.weekend();

  @override
  Future<List<Song>> liveMix() => LiveMix.build();

  @override
  Future<void> play(List<Song> songs) => PlaybackService.instance.playQueue(songs, 0);

  @override
  Song? current() => PlaybackUi.instance.song.value;

  @override
  DateTime now() => DateTime.now();
}

final hubRepositoryProvider =
    Provider<HubRepository>((ref) => const AppHubRepository());
