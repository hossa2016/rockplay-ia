import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'app_log.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:youtube_player_iframe/youtube_player_iframe.dart' as yt show PlayerState;
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';

import '../models/song.dart';
import 'deezer_service.dart';
import 'embed_bridge.dart';
import 'eq_service.dart';
import 'library_service.dart';
import 'music_api_service.dart';
import 'mix_service.dart';
import 'block_service.dart';
import 'music_mode.dart';
import 'radio_now.dart';
import 'file_store.dart';
import 'song_fix.dart';
import 'auto_continue.dart';
import 'bt_resume.dart';
import 'auto_browse.dart';
import 'radio_service.dart';
import 'data_saver.dart';
import 'download_service.dart';
import 'loudness_service.dart';
import 'prefs.dart';
import 'pref_keys.dart';
import 'player/queue_manager.dart';
import 'player/recovery_policy.dart';
import 'player/sleep_timer.dart';
import 'player/stall_watchdog.dart';
import 'player/watchdog_switch.dart';
import 'player/volume_mixer.dart';
import 'cut_diag.dart';
import 'audio_engine.dart';
import 'net_state.dart';
import 'skip_memory.dart';

part 'audio_handler_carga.dart';
part 'audio_handler_cola.dart';
part 'audio_handler_vigilante.dart';
part 'audio_handler_volumen.dart';
part 'audio_handler_inicio.dart';

/// Estado observable compartido entre el handler y PlaybackService.
/// Lo crea PlaybackService (así los streams existen antes de init()).
class PlaybackSubjects {
  final BehaviorSubject<Song?> currentSong = BehaviorSubject<Song?>.seeded(null);
  final BehaviorSubject<bool> playing = BehaviorSubject<bool>.seeded(false);
  final BehaviorSubject<bool> loading = BehaviorSubject<bool>.seeded(false);
  final BehaviorSubject<String?> error = BehaviorSubject<String?>.seeded(null);
  /// Estado normal (no es un error): «Cargando…», «Buscando otra versión…».
  final BehaviorSubject<String?> status = BehaviorSubject<String?>.seeded(null);
  /// Video de la canción que falló (para «Abrir en YouTube» la correcta).
  final BehaviorSubject<String?> errorVideo = BehaviorSubject<String?>.seeded(null);
  final BehaviorSubject<Duration> position =
      BehaviorSubject<Duration>.seeded(Duration.zero);
  final BehaviorSubject<Duration?> duration =
      BehaviorSubject<Duration?>.seeded(null);
  final BehaviorSubject<List<Song>> queue =
      BehaviorSubject<List<Song>>.seeded(const <Song>[]);
  final BehaviorSubject<int?> currentIndex = BehaviorSubject<int?>.seeded(null);

  /// 0 = sin repetir, 1 = repetir lista, 2 = repetir canción.
  final BehaviorSubject<int> repeat = BehaviorSubject<int>.seeded(0);

  /// Temporizador para dormir: null = apagado; texto con el tiempo restante.
  final BehaviorSubject<String?> sleepLabel = BehaviorSubject<String?>.seeded(null);
}

/// Handler de audio_service: gestiona cola, resolución de URL y just_audio.
/// La cola la llevamos nosotros (no ConcatenatingAudioSource) porque las URL
/// de YouTube se resuelven de forma perezosa y caducan.
class RockPlayAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  Timer? _embedSaveTimer;
  RockPlayAudioHandler(this._s) {
    _init();
  }

  final PlaybackSubjects _s;
  final AudioPlayer _player = AudioPlayer(
    // Las llamadas se manejan en _init (pausa, espera y reconexión).
    handleInterruptions: false,
    audioPipeline: AudioPipeline(
        androidAudioEffects: [EqService.instance.androidEq, _boost]),
  );
  /// «Volumen parejo» en archivos guardados: sube lo que suena bajito.
  static final AndroidLoudnessEnhancer _boost = AndroidLoudnessEnhancer();
  /// Volumen final (temporizador, fundidos, locutor, «Volumen parejo»).
  final VolumeMixer _vol = VolumeMixer();
  /// Se está grabando la canción (sin fundidos ni ajustes de volumen).
  bool get recording => _vol.recording;
  void setRecording(bool on) {
    _vol.recording = on;
    _vol.invalidate();
    _applyVol();
  }
  String _normFor = '';

  /// Cola y posición (lógica pura en QueueManager).
  final QueueManager _q = QueueManager();
  List<Song> get _songs => _q.songs;
  set _songs(List<Song> v) => _q.songs = v;
  int get _index => _q.index;
  set _index(int v) => _q.index = v;
  int _gen = 0; // token de la carga vigente
  bool _resolving = false;
  int _recoveredIndex = -1;

  String _stage = '';
  String _notice = '';
  Timer? _tick;
  String _lastDetail = '';
  // Motores de audio (fase 3): el video de YouTube y just_audio.
  final EmbedEngine _embedEngine = EmbedEngine();
  late final FileEngine _fileEngine = FileEngine(_player);

  /// Suena un video de YouTube (la radio usa just_audio aunque _useEmbed
  /// siga activo).
  bool get _video => _useEmbed && !_radio;

  /// El motor de lo que suena ahora.
  AudioEngine get _engine => _video ? _embedEngine : _fileEngine;

  bool get _embedPlaying => _embedEngine.playing;
  set _embedPlaying(bool v) => _embedEngine.playing = v;
  final Set<String> _badIds = <String>{};
  /// Cuándo buscar otra versión, saltar o detenerse (lógica pura).
  final RecoveryPolicy _rec = RecoveryPolicy();
  String _handledErrFor = '';
  Duration get _embedPos => _embedEngine.position;
  set _embedPos(Duration d) => _embedEngine.position = d;
  Duration? _resumeAt; // posición pendiente al restaurar la cola
  int _resumeIdx = -1; // canción a la que pertenece _resumeAt
  Timer? _saveTimer;
  Timer? _sleepTimer;
  final SleepTimer _sleep = SleepTimer();

  // ---- Vigilante: la música debe sonar (fuera de la app / pantalla apagada).
  /// El usuario quiere que suene (se apaga al pausar, detener, dormir o
  /// terminar la cola).
  bool _wantPlayV = false;

  /// Por qué se dejó de querer que suene (para el registro) y si fue a
  /// propósito (botón de la app, detener, temporizador de dormir).
  DateTime? _stopAt;
  bool _stopExplicit = false;

  /// Cuándo terminó sola la última canción (paso a la siguiente).
  DateTime? _endedAt;

  /// La pausa la pidió un botón de la app (no Android ni Bluetooth).
  bool _pauseFromApp = false;

  void _stopWanting(String why, {bool explicit = false}) {
    if (_wantPlayV) AppLog.i('audio', 'Pausa: $why');
    CutDiag.log('audio', 'pausa: $why');
    _stopAt = DateTime.now();
    _stopExplicit = explicit;
    _wantPlay = false;
  }

  /// Red de seguridad: la canción terminó sola y, al cargar la siguiente,
  /// quedó en pausa sin que la pausaras tú. Sigue sonando.
  bool _keepGoingAfterEnd() {
    final e = _endedAt;
    final st = _stopAt;
    if (_wantPlayV || e == null || st == null || _stopExplicit) return false;
    final now = DateTime.now();
    if (now.difference(e) > const Duration(seconds: 6) ||
        st.isBefore(e.subtract(const Duration(seconds: 2)))) {
      return false;
    }
    AppLog.i('audio',
        'Red de seguridad: la siguiente canción quedó en pausa sin que la pausaras; sigue sonando.');
    _wantPlay = true;
    return true;
  }

  bool get _wantPlay => _wantPlayV;
  set _wantPlay(bool v) {
    _wantPlayV = v;
    _syncWatchdog();
  }
  /// Llamada u otra app con audio: no pelear por el sonido.
  bool _interruptedV = false;
  bool get _interrupted => _interruptedV;
  set _interrupted(bool v) {
    _interruptedV = v;
    _syncWatchdog();
  }
  /// Cuándo empezó la interrupción (para no esperar para siempre).
  DateTime? _interruptedAt;
  /// La interrupción parece una llamada: se sondea si ya terminó.
  bool _callWait = false;
  bool _probing = false;
  final StallWatchdog _wd = StallWatchdog();
  // ignore: unused_field
  /// Vigilante de atascos: corre solo mientras debe sonar o hay una llamada.
  late final WatchdogSwitch _watchdog =
      WatchdogSwitch(const Duration(seconds: 4), () => _checkStall());
  void _syncWatchdog() =>
      _watchdog.sync(wantPlay: _wantPlayV, interrupted: _interruptedV);
  bool _radio = false; // sonando una emisora en vivo con just_audio

  // ---- Volumen suave: fundido entre canciones y al apagar con el temporizador.
  Timer? _rampTimer;

  /// Modo ensayo: velocidad y tono. Solo con archivos guardados o propios
  /// (el reproductor de video no lo permite). Devuelve false si no aplica.
  Future<bool> setRate(double speed, double pitch) async {
    if (_useEmbed) return false;
    try {
      await _player.setSpeed(speed);
      await _player.setPitch(pitch);
      return true;
    } catch (err) {
      AppLog.w('audio_handler', err);
      return false;
    }
  }

  bool get rateAvailable => !_useEmbed;

  /// Locutor: baja la música mientras habla.
  void duck(bool on) {
    _vol.duck = on ? 0.22 : 1;
    _applyVol();
  }

  /// Despertador: el volumen empieza bajo y sube hasta el máximo en [d].
  void rampUp(Duration d) {
    _rampTimer?.cancel();
    _vol.ramp = 0.4;
    _applyVol();
    final start = DateTime.now();
    _rampTimer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      final f = DateTime.now().difference(start).inMilliseconds /
          d.inMilliseconds;
      _vol.ramp = f >= 1 ? 1 : 0.4 + 0.6 * f;
      _applyVol();
      if (f >= 1) t.cancel();
    });
  }

  StreamSubscription<IcyMetadata?>? _icySub;

  // ------------------------------------------------- init (audio_handler_inicio.dart)

  bool get hasNextTrack => _q.hasNext;

  bool _continuing = false;

  bool get hasPreviousTrack => _index > 0;

  // ---------------------------------------------------------- API de cola

  Future<void> playQueue(List<Song> songs, int index) async {
    if (songs.isEmpty) return;
    MusicModeService.queueMode = MusicModeService.mode.value;
    // Quita artistas bloqueados, pero respeta la canción que tocaste.
    final chosen = songs[index.clamp(0, songs.length - 1)];
    final bl = BlockService.instance;
    _songs = [
      for (final s in songs)
        if (identical(s, chosen) || !bl.isBlockedSong(s)) s
    ];
    final i = _songs.indexOf(chosen).clamp(0, _songs.length - 1);
    _resumeAt = null; // cola nueva: nada que reanudar a mitad
    _publishQueue();
    await _startAt(i);
  }

  /// Los títulos de YouTube traen códigos HTML (I&#39;m → I'm).
  static String _unescape(String t) => t
      .replaceAll('&#39;', "'")
      .replaceAll('&#039;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  /// Carga y reproduce la canción [index]; si falla, avisa y salta a la
  /// siguiente (hasta [RecoveryPolicy.maxLoadFailures] seguidas).
  bool _useEmbed = true;

  /// Limpia un título de YouTube para buscar otra versión: quita números de
  /// pista, años, paréntesis y palabras como HD / Official / Live.
  static String _cleanQuery(String q) {
    var t = q
        .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
        .replaceAll(RegExp(r'^\s*\d{1,2}\s*[-.)]\s*'), '')
        .replaceAll(
            RegExp(
                r'\b(hd|hq|4k|official|oficial|video|audio|lyrics?|letra|live|en vivo|remaster(ed)?|studio version|version)\b',
                caseSensitive: false),
            ' ')
        .replaceAll(RegExp(r'\b(19|20)\d{2}\b'), ' ')
        .replaceAll(RegExp(r'\s+-\s+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return t.isEmpty ? q : t;
  }

  final Set<String> _embedOk = <String>{};
  bool _prefBusy = false;

  // Sin red (o red muy lenta): la canción espera en vez de saltarse y se
  // reintenta sola cuando vuelve internet.
  bool _netWaiting = false;
  // Audífono Bluetooth: el último conectado y la espera para reanudar.
  String? _lastBt;
  final BtResumeLogic _btWait = BtResumeLogic();
  void Function()? _netUnlisten;
  Timer? _netPoll;
  int _netTriesIdx = -1;
  int _netTries = 0;
  // Reconexiones seguidas de la radio (se reinicia al sonar).
  int _radioRetries = 0;

  // ------------------------------------------------- Controles (AudioHandler)

  @override
  Future<void> play() async {
    _wantPlay = true;
    _btWait.clear();
    _interrupted = false;
    _callWait = false;
    _interruptedAt = null;
    _wd.reset();
    if (_netWaiting && _index >= 0 && _index < _songs.length) {
      // Esperaba la red: se intenta ya.
      _clearNetWait();
      return _songs[_index].isRadio ? _startRadio(_index) : _startEmbed(_index);
    }
    if (_radio) {
      // En vivo: reconecta en vez de reanudar lo que quedó en el búfer.
      if (_index >= 0 && !_resolving) return _startRadio(_index);
      return;
    }
    // Antes de dar play: que Android vuelva a mostrar el video oculto.
    if (_video) EmbedBridge.instance.setWanted(true);
    if (_index >= 0 && !_resolving && _engine.needsReload(_songs[_index])) {
      if (_video) _rec.resetEmbedFailures();
      return _startAt(_index);
    }
    return _engine.resume();
  }

  /// Pausa desde un botón de la app (cuenta como pausa tuya).
  Future<void> pauseFromApp() {
    _pauseFromApp = true;
    return pause();
  }

  @override
  Future<void> pause() async {
    final app = _pauseFromApp;
    _pauseFromApp = false;
    // Tu pausa cancela «seguir al volver el audífono».
    if (app) _btWait.clear();
    _stopWanting(
        app
            ? 'botón de la app'
            : 'la pidió Android (notificación, audífono, reloj o carro)',
        explicit: app);
    _interrupted = false;
    _callWait = false;
    _clearNetWait();
    if (_radio) return _player.pause();
    if (_video) {
      _scheduleSave(); // guarda la posición al pausar
      return _engine.pause();
    }
    await _engine.pause();
    unawaited(_savePos()); // MP3: también recuerda el segundo
  }

  @override
  Future<void> stop() async {
    _stopWanting('detener', explicit: true);
    _clearNetWait();
    _gen++;
    _resolving = false;
    _s.status.add(null);
    if (_useEmbed) unawaited(EmbedBridge.instance.pause());
    await _player.stop();
    _radio = false;
    await _icySub?.cancel();
    _icySub = null;
    _broadcast();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_resolving || _radio) return;
    await _engine.seek(position);
    _s.position.add(position);
  }

  // -------------------------------------------- Android Auto (modo carro)

  static const Map<String, String> _browse = {
    'cola': 'Cola actual',
    'fav': 'Favoritos',
    'hist': 'Historial',
    'radio': 'Mis emisoras',
    'mix': 'Tu mix',
  };

  /// Últimos resultados de la búsqueda por voz o texto del carro.
  List<Song> _autoSearch = const [];

  /// Menú que muestra el carro: Cola, Favoritos, Historial y emisoras.
  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
      [Map<String, dynamic>? options]) async {
    // Con el menú del carro apagado no se lista nada (ver AutoBrowse).
    if (!AutoBrowse.on.value) return <MediaItem>[];
    if (parentMediaId == AudioService.browsableRootId) {
      return [
        for (final e in _browse.entries)
          MediaItem(id: 'cat:${e.key}', title: e.value, playable: false)
      ];
    }
    if (parentMediaId == AudioService.recentRootId) {
      final m = mediaItem.valueOrNull;
      return m == null ? <MediaItem>[] : [m];
    }
    if (!parentMediaId.startsWith('cat:')) return <MediaItem>[];
    final cat = parentMediaId.substring(4);
    final l = await _browseList(cat);
    return [
      for (var i = 0; i < l.length && i < 100; i++)
        MediaItem(
          id: 'p:$cat:$i',
          title: _unescape(l[i].title),
          artist: _unescape(l[i].artist),
          artUri: l[i].image.isEmpty ? null : Uri.tryParse(l[i].image),
          playable: true,
        )
    ];
  }

  /// Android Auto: buscar (por voz o con el teclado del carro).
  @override
  Future<List<MediaItem>> search(String query,
      [Map<String, dynamic>? extras]) async {
    if (!AutoBrowse.on.value) return <MediaItem>[];
    try {
      _autoSearch = (await MusicApiService.shared.search(query)).take(30).toList();
    } catch (err) {
      AppLog.w('audio_handler', err);
      _autoSearch = const [];
    }
    return [
      for (var i = 0; i < _autoSearch.length; i++)
        MediaItem(
          id: 'p:busq:$i',
          title: _unescape(_autoSearch[i].title),
          artist: _unescape(_autoSearch[i].artist),
          artUri: _autoSearch[i].image.isEmpty
              ? null
              : Uri.tryParse(_autoSearch[i].image),
          playable: true,
        )
    ];
  }

  /// «Ok Google, pon Soda Stereo en RockPlay»: busca y reproduce. Sin
  /// texto, suena Tu mix.
  @override
  Future<void> playFromSearch(String query,
      [Map<String, dynamic>? extras]) async {
    final q = query.trim();
    final l = q.isEmpty
        ? await _browseList('mix')
        : (await search(q)).isEmpty
            ? <Song>[]
            : _autoSearch;
    if (l.isNotEmpty) await playQueue(l, 0);
  }

  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    final parts = mediaId.split(':');
    if (parts.length != 3 || parts[0] != 'p') return;
    final cat = parts[1];
    final i = int.tryParse(parts[2]) ?? 0;
    if (cat == 'cola') {
      if (i >= 0 && i < _songs.length) await _startAt(i);
      return;
    }
    final l = await _browseList(cat);
    if (i < 0 || i >= l.length) return;
    if (cat == 'radio') {
      await playQueue([l[i]], 0);
      return;
    }
    await playQueue(l, i);
  }

  @override
  Future<void> skipToNext() async {
    // Saltada en los primeros 30 s: el asistente la evitará después.
    if (_index >= 0 &&
        _index < _songs.length &&
        _wantPlay &&
        _engine.position < const Duration(seconds: 30)) {
      unawaited(SkipMemory.instance.add(_songs[_index]));
    }
    if (hasNextTrack) {
      await _startAt(_index + 1);
    } else if (_s.repeat.value == 1 && _songs.isNotEmpty) {
      await _startAt(0);
    } else {
      await _tryContinue();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_index < 0) return;
    if (_radio) {
      if (hasPreviousTrack) await _startAt(_index - 1);
      return;
    }
    // Más de 3 s: al inicio de la canción; si no, la anterior.
    if (_engine.position > const Duration(seconds: 3) || !hasPreviousTrack) {
      await _engine.seek(Duration.zero);
      return;
    }
    await _startAt(_index - 1);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _songs.length) return;
    await _startAt(index);
  }

  // ------------------------------------------------------- Cola editable

  void qRemove(int i) {
    _resumeAt = null; // la cola cambió: el segundo guardado ya no aplica
    if (!_q.remove(i)) return;
    _s.currentIndex.add(_index);
    _publishQueue();
  }

  /// [to] como lo entrega ReorderableListView (antes de quitar el elemento).
  void qMove(int from, int to) {
    _resumeAt = null; // la cola cambió: el segundo guardado ya no aplica
    if (!_q.move(from, to)) return;
    _s.currentIndex.add(_index);
    _publishQueue();
  }

  void qPlayNext(Song s) {
    _resumeAt = null; // la cola cambió: el segundo guardado ya no aplica
    if (_songs.isEmpty) {
      playQueue([s], 0);
      return;
    }
    _q.insertNext(s);
    _publishQueue();
  }

  void qAdd(Song s) {
    if (_songs.isEmpty) {
      playQueue([s], 0);
      return;
    }
    _q.add(s);
    _publishQueue();
  }

  /// Baraja solo lo que viene después de la canción actual.
  void qShuffle() {
    if (_q.shuffleRest()) _publishQueue();
  }

  /// Deshace el último «Aleatorio» (si la cola no cambió de tamaño).
  void qUnshuffle() {
    if (_q.unshuffle()) _publishQueue();
  }

  void setRepeat(int mode) => _s.repeat.add(mode.clamp(0, 2));

  // --------------------------------------------- Temporizador para dormir

  /// [d] null y endOfSong false = apagar.
  void setSleep(Duration? d, {bool endOfSong = false}) {
    _clearSleep();
    _s.sleepLabel.add(_sleep.set(d, atEnd: endOfSong, now: DateTime.now()));
    if (_sleep.at == null) return;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final tick = _sleep.tick(DateTime.now());
      if (tick.fire) {
        unawaited(StopLog.record('El temporizador de dormir apagó la música.'));
        // Pausa ya en silencio y luego deja el volumen normal para mañana.
        pause().whenComplete(() {
          Future<void>.delayed(const Duration(milliseconds: 600), _clearSleep);
        });
      }
      if (tick.stop) {
        t.cancel();
        return;
      }
      final v = tick.volume;
      if (v != null) {
        _vol.sleep = v;
        _applyVol();
      }
      _s.sleepLabel.add(tick.label);
    });
  }

  // ------------------------------------------------ Cola guardada en disco

  /// Recupera la cola de la sesión anterior (en pausa, lista para ▶).
  Future<void> restore() async {
    try {
      if (_songs.isNotEmpty) return;
      final sp = await Prefs.get();
      final raw = sp.getString(PrefKeys.queue);
      if (raw == null) return;
      final saved =
          QueueManager.parse(jsonDecode(raw) as Map<String, dynamic>);
      if (saved == null) return;
      final list = saved.songs;
      _songs = list;
      var i = saved.index;
      var p = Duration(seconds: saved.position);
      var dd = saved.duration;
      // La posición más reciente va aparte (se guarda sin la cola).
      try {
        final pr = await FileStore.read('queue_pos_v1');
        final q = pr == null
            ? null
            : QueueManager.parsePos(
                jsonDecode(pr) as Map<String, dynamic>, list);
        if (q != null) {
          i = q.index;
          p = Duration(seconds: q.position);
          dd = q.duration ?? dd;
        }
      } catch (e) { AppLog.w('audio_handler', e); }
      _publishQueue();
      _setIndex(i);
      _resumeAt = p > const Duration(seconds: 3) ? p : null;
      _resumeIdx = i;
      _s.position.add(p);
      // Duración conocida al reanudar (sin «--:--»).
      final d = dd;
      if (d != null && d > 0) _s.duration.add(Duration(seconds: d));
      _broadcast();
      unawaited(_fixQueueTitles());
    } catch (e) { AppLog.w('audio_handler', e); }
  }

  @override
  Future<void> onTaskRemoved() async {
    // Si no está sonando ni quieres que suene, cerrar el servicio al quitar
    // la app de recientes. Se mira lo que quieres, no el motor: entre dos
    // canciones el video aún no suena y antes se cortaba la música.
    if (!_wantPlay && !_engine.playing) await stop();
  }
}
