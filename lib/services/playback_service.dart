import 'net_state.dart';
import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/player_controller.dart';
import '../models/song.dart';
import 'audio_handler.dart';
import 'auto_continue.dart';
import 'download_service.dart';
import 'loudness_service.dart';
import 'prefs.dart';
import 'app_log.dart';
import 'pref_keys.dart';

/// Fachada de reproducción para la UI. Audio puro (just_audio) dentro de un
/// servicio en primer plano (audio_service): sigue sonando con la pantalla
/// apagada y muestra notificación y controles de bloqueo.
class PlaybackService implements PlayerController {
  PlaybackService._();
  static final PlaybackService instance = PlaybackService._();

  final PlaybackSubjects _s = PlaybackSubjects();
  RockPlayAudioHandler? _handler;
  Future<void>? _initFuture;

  /// Idempotente. Llamar antes de runApp.
  Future<void> init() => _initFuture ??= _doInit();

  /// Permisos del sistema. Se piden con la app ya dibujada (antes salían
  /// sobre una pantalla vacía y frenaban el arranque).
  Future<void> askPermissions() async {
    try {
      // Android 13+: sin este permiso la notificación no se muestra.
      await Permission.notification.request();
    } catch (e) { AppLog.w('playback_service', e); }
    try {
      // La exención de batería ya no se pide al primer arranque: solo si la
      // última vez la música se cortó sola (el sistema cerró la app mientras
      // sonaba). Así la app no gasta de más en teléfonos que no la cortan.
      final sp = await Prefs.get();
      final cut = sp.getBool(PrefKeys.wasPlaying) ?? false;
      if (cut && sp.getBool('battery_asked') != true) {
        await sp.setBool('battery_asked', true);
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (e) { AppLog.w('playback_service', e); }
    _watchCuts();
  }

  bool _watching = false;

  /// Guarda si está sonando (solo al cambiar). Si el proceso muere con la
  /// música sonando, al abrir queda «true»: eso es un corte.
  void _watchCuts() {
    if (_watching) return;
    _watching = true;
    bool? last;
    playing.listen((p) async {
      if (p == last) return;
      last = p;
      try {
        final sp = await Prefs.get();
        await sp.setBool(PrefKeys.wasPlaying, p);
      } catch (e) { AppLog.w('playback_service', e); }
    });
  }

  Future<void> _doInit() async {
    unawaited(AutoContinue.load());
    unawaited(FadePrefs.load());
    unawaited(LoudnessService.instance.load());
    // El índice de «Sin internet» se carga sin frenar el arranque.
    unawaited(DownloadService.instance.load());
    // Avisos de red: el reproductor espera sin internet y sigue al volver.
    NetState.start();
    _handler = await AudioService.init<RockPlayAudioHandler>(
      builder: () => RockPlayAudioHandler(_s),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.rockplay.audio',
        androidNotificationChannelName: 'RockPlay IA',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
    unawaited(_handler!.restore());
  }

  Future<RockPlayAudioHandler> _h() async {
    await init();
    return _handler!;
  }

  @override
  Future<void> playQueue(List<Song> songs, int index) async =>
      (await _h()).playQueue(songs, index);
  @override
  Future<void> play() async => (await _h()).play();
  @override
  Future<void> pause() async => (await _h()).pauseFromApp();
  @override
  Future<void> next() async => (await _h()).skipToNext();
  @override
  Future<void> previous() async => (await _h()).skipToPrevious();
  @override
  Future<void> seek(Duration position) async => (await _h()).seek(position);
  /// Despertador: sube el volumen poco a poco durante [d].
  Future<void> rampUp(Duration d) async => (await _h()).rampUp(d);
  Future<void> duck(bool on) async => (await _h()).duck(on);
  Future<bool> setRate(double speed, double pitch) async =>
      (await _h()).setRate(speed, pitch);
  Future<bool> rateAvailable() async => (await _h()).rateAvailable;
  Future<void> setRecording(bool on) async => (await _h()).setRecording(on);

  // Cola editable, repetir, temporizador.
  @override
  Future<void> queueRemove(int i) async => (await _h()).qRemove(i);
  @override
  Future<void> queueMove(int from, int to) async => (await _h()).qMove(from, to);
  Future<void> queuePlayNext(Song s) async => (await _h()).qPlayNext(s);
  Future<void> queueAdd(Song s) async => (await _h()).qAdd(s);
  @override
  Future<void> queueShuffle() async => (await _h()).qShuffle();
  @override
  Future<void> queueUnshuffle() async => (await _h()).qUnshuffle();
  @override
  Future<void> setRepeat(int mode) async => (await _h()).setRepeat(mode);
  Future<void> setSleep(Duration? d, {bool endOfSong = false}) async =>
      (await _h()).setSleep(d, endOfSong: endOfSong);
  Stream<int> get repeat => _s.repeat.stream;
  Stream<String?> get sleepLabel => _s.sleepLabel.stream;

  Stream<Song?> get currentSong => _s.currentSong.stream;
  Stream<bool> get playing => _s.playing.stream;
  bool get isPlaying => _s.playing.valueOrNull ?? false;
  Stream<bool> get loading => _s.loading.stream;

  /// Mensaje en español cuando una canción falla; después emite null (~4 s).
  Stream<String?> get error => _s.error.stream;
  /// Estado normal de carga («Cargando…»); no es un error.
  Stream<String?> get status => _s.status.stream;
  Stream<String?> get errorVideo => _s.errorVideo.stream;
  Stream<Duration> get position => _s.position.stream;
  Stream<Duration?> get duration => _s.duration.stream;
  Stream<List<Song>> get queue => _s.queue.stream;
  Stream<int?> get currentIndex => _s.currentIndex.stream;
  List<Song> get queueNow => _s.queue.valueOrNull ?? const [];
  int get indexNow => _s.currentIndex.valueOrNull ?? 0;

  @override
  bool get hasNext {
    final i = _s.currentIndex.valueOrNull;
    if (i == null) return false;
    final q = _s.queue.value;
    final n = q.length;
    if (i + 1 < n || (_s.repeat.value == 1 && n > 0)) return true;
    // Con «Seguir con música parecida», siempre hay una siguiente.
    return AutoContinue.on.value && n > 0 && i < n && !q[i].isRadio;
  }

  @override
  bool get hasPrevious {
    final i = _s.currentIndex.valueOrNull;
    return i != null && i > 0;
  }
}
