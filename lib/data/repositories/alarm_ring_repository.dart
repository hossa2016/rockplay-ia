import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/alarm_service.dart';
import '../../services/app_log.dart';
import '../../services/energy_sort.dart';
import '../../services/library_service.dart';
import '../../services/mix_service.dart';
import '../../services/music_mode.dart';
import '../../services/playback_service.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';
import '../../services/radio_service.dart';
import '../../services/station_voice.dart';

export '../../services/alarm_service.dart' show Alarm, AlarmSource;

/// Lo que pasa cuando suena una alarma: la música, el estado del aviso del
/// sistema y el reproductor.
abstract interface class AlarmRingRepository {
  /// Arranca lo que suena en la alarma; false si no hubo qué poner.
  /// [beforePlay] se llama justo antes de que empiece la cola.
  Future<bool> playSource(Alarm a, {VoidCallback? beforePlay});

  Future<void> startRinging(int id);

  /// La música ya suena: quita el respaldo del sistema.
  Future<void> musicStarted(int id);
  Future<void> snooze(int id);
  Future<void> dismiss(int id);

  /// Mostrar la pantalla sobre el bloqueo.
  Future<void> overLock(bool on);
  Duration get backupDelay;

  /// Tono de respaldo incluido según el modo.
  String get backupAsset;
  Future<void> pause();

  ValueListenable<bool> get playing;
  ValueListenable<Duration> get position;
  ValueListenable<Song?> get song;
  void warn(Object e);
}

class AppAlarmRingRepository implements AlarmRingRepository {
  const AppAlarmRingRepository();

  @override
  Future<bool> playSource(Alarm a, {VoidCallback? beforePlay}) async {
    List<Song> songs = const [];
    try {
      switch (a.source) {
        case AlarmSource.radio:
          final st = RadioStation.fromJson(jsonDecode(a.payload) as Map<String, dynamic>);
          songs = [st.toSong()];
          break;
        case AlarmSource.song:
          songs = [Song.fromJson(jsonDecode(a.payload) as Map<String, dynamic>)];
          break;
        case AlarmSource.list:
          if (a.payload == 'fav') {
            songs = await LibraryService.instance.favorites();
          } else {
            for (final p in await PlaylistService.instance.all()) {
              if (p.id == a.payload) songs = List<Song>.of(p.songs);
            }
          }
          songs = List<Song>.of(songs)..shuffle();
          break;
        case AlarmSource.mix:
          final artists = await MixService.personalArtists();
          if (artists.isNotEmpty) {
            songs = await MixService.buildMix(artists, pick: 40, perArtist: 6)
                .firstWhere((l) => l.length >= 5, orElse: () => const <Song>[])
                .timeout(const Duration(seconds: 12), onTimeout: () => const <Song>[]);
          }
          if (songs.isEmpty) {
            songs = List<Song>.of(await LibraryService.instance.favorites())..shuffle();
          }
          break;
      }
    } catch (e) {
      AppLog.w('alarm_ring_screen', e);
    }
    if (songs.isEmpty) return false;
    // Curva de energía: arranca suave y va subiendo.
    if (a.source != AlarmSource.song) songs = await EnergySort.rising(songs);
    if (a.ramp) await PlaybackService.instance.rampUp(const Duration(seconds: 30));
    beforePlay?.call();
    await PlaybackService.instance.playQueue(songs, 0);
    // «Buenos días del locutor»: cuando ya sonó un poco la primera canción.
    if (a.brief) {
      unawaited(Future<void>.delayed(const Duration(seconds: 25), StationVoice.morning));
    }
    return true;
  }

  @override
  Future<void> startRinging(int id) => AlarmService.instance.startRinging(id);

  @override
  Future<void> musicStarted(int id) => AlarmService.instance.musicStarted(id);

  @override
  Future<void> snooze(int id) => AlarmService.instance.snooze(id);

  @override
  Future<void> dismiss(int id) => AlarmService.instance.dismiss(id);

  @override
  Future<void> overLock(bool on) => AlarmService.overLock(on);

  @override
  Duration get backupDelay => AlarmService.backupDelay;

  @override
  String get backupAsset =>
      MusicModeService.general ? 'assets/sounds/soft_chime.ogg' : 'assets/sounds/rock_riff.ogg';

  @override
  Future<void> pause() => PlaybackService.instance.pause();

  @override
  ValueListenable<bool> get playing => PlaybackUi.instance.playing;

  @override
  ValueListenable<Duration> get position => PlaybackUi.instance.position;

  @override
  ValueListenable<Song?> get song => PlaybackUi.instance.song;

  @override
  void warn(Object e) => AppLog.w('alarm_ring_screen', e);
}

final alarmRingRepositoryProvider =
    Provider<AlarmRingRepository>((ref) => const AppAlarmRingRepository());
