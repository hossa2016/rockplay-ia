import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/backup_service.dart';
import '../../services/radio_service.dart';
import '../../services/release_watch.dart';
import '../../services/stats_service.dart';

export '../../services/radio_service.dart' show RadioStation;

/// Lo que hiciste y lo que la app te recuerda: tus números de escucha, la
/// última emisora, los discos nuevos ya vistos y el aviso de copia de
/// seguridad.
abstract interface class ActivityRepository {
  /// Tus [n] artistas más escuchados de los últimos [days] días.
  Future<List<String>> topArtists({int days = 7, int n = 5});

  /// La última emisora (y un aviso que cambia cuando oyes otra).
  Future<RadioStation?> lastRadio();
  ValueListenable<int> get lastRadioChanged;

  /// Discos nuevos: si ya se vio cada uno.
  Future<void> loadSeenReleases();
  bool isNewRelease(String albumId);
  Future<void> markReleasesSeen(Iterable<String> ids);

  /// ¿Toca recordar la copia? (y un aviso que cambia al hacer una).
  Future<bool> backupDue();
  ValueListenable<int> get backupDone;
  Future<void> snoozeBackup();
}

class AppActivityRepository implements ActivityRepository {
  const AppActivityRepository();

  @override
  Future<List<String>> topArtists({int days = 7, int n = 5}) async {
    final plays = await StatsService.instance.plays(days: days);
    return StatsService.topArtists(plays, n: n).map((a) => a.name).toList();
  }

  @override
  Future<RadioStation?> lastRadio() => RadioService.instance.last();
  @override
  ValueListenable<int> get lastRadioChanged => RadioService.instance.lastChanged;

  @override
  Future<void> loadSeenReleases() => ReleaseWatch.ensureLoaded();
  @override
  bool isNewRelease(String albumId) => ReleaseWatch.isNew(albumId);
  @override
  Future<void> markReleasesSeen(Iterable<String> ids) => ReleaseWatch.markSeen(ids);

  @override
  Future<bool> backupDue() => BackupService.shouldRemind();
  @override
  ValueListenable<int> get backupDone => BackupService.done;
  @override
  Future<void> snoozeBackup() => BackupService.snooze();
}

final activityRepositoryProvider =
    Provider<ActivityRepository>((ref) => const AppActivityRepository());
