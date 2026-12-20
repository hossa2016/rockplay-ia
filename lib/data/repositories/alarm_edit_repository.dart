import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/alarm_service.dart';
import '../../services/library_service.dart';
import '../../services/music_mode.dart';
import '../../services/playlist_service.dart';
import '../../services/radio_service.dart';

export '../../services/alarm_service.dart' show Alarm, AlarmSource;
export '../../services/playlist_service.dart' show Playlist;
export '../../services/radio_service.dart' show RadioStation;

/// Crear y editar una alarma: con qué suena y guardarla.
abstract interface class AlarmEditRepository {
  Future<int> newId();
  Future<List<RadioStation>> stations();
  Future<List<Playlist>> playlists();
  Future<List<Song>> favorites();

  /// Pide los permisos de alarma exacta y notificaciones si faltan.
  Future<void> requestPermissions();
  Future<void> save(Alarm a);
  Future<void> delete(int id);

  /// Nombre del tono incluido («riff de rock» o «tono suave»).
  String get tone;
  bool get general;
}

class AppAlarmEditRepository implements AlarmEditRepository {
  const AppAlarmEditRepository();

  @override
  Future<int> newId() => AlarmService.instance.newId();

  @override
  Future<List<RadioStation>> stations() => RadioService.instance.saved();

  @override
  Future<List<Playlist>> playlists() => PlaylistService.instance.all();

  @override
  Future<List<Song>> favorites() => LibraryService.instance.favorites();

  @override
  Future<void> requestPermissions() => AlarmService.instance.requestPermissions();

  @override
  Future<void> save(Alarm a) => AlarmService.instance.save(a);

  @override
  Future<void> delete(int id) => AlarmService.instance.delete(id);

  @override
  String get tone => MusicModeService.profile.alarmTone;

  @override
  bool get general => MusicModeService.general;
}

final alarmEditRepositoryProvider =
    Provider<AlarmEditRepository>((ref) => const AppAlarmEditRepository());
