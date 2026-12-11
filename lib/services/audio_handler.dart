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
import 'stream_resolver.dart';
import 'data_saver.dart';
import 'block_service.dart';
import 'music_mode.dart';
import 'radio_now.dart';
import 'file_store.dart';
import 'song_fix.dart';
import 'auto_continue.dart';
import 'auto_browse.dart';
import 'radio_service.dart';
import 'download_service.dart';
import 'loudness_service.dart';
import 'prefs.dart';
import 'pref_keys.dart';

part 'audio_handler_carga.dart';
part 'audio_handler_cola.dart';
part 'audio_handler_vigilante.dart';
part 'audio_handler_volumen.dart';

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
  double _normVol = 1; // «Volumen parejo»: factor de la canción actual
  /// Se está grabando la canción (sin fundidos ni ajustes de volumen).
  bool recording = false;
  void setRecording(bool on) {
    recording = on;
    _appliedVol = -1;
    _applyVol();
  }
  String _normFor = '';

  final MusicApiService _api = MusicApiService.shared;
  final StreamResolver _resolver = StreamResolver.instance;

  List<Song> _songs = <Song>[];
  int _index = -1;
  int _gen = 0; // token de la carga vigente
  bool _resolving = false;
  int _recoveredIndex = -1;
  int _prefetchedFor = -2;

  String _stage = '';
  final DeezerService _deezer = DeezerService();
  DateTime? _ytDownUntil;
  String _notice = '';
  Timer? _tick;
  static const int _maxConsecutiveFailures = 2;
  String _lastDetail = '';
  bool _embedPlaying = false;
  int _chainSkips = 0; // canciones saltadas seguidas por no poder reproducirse
  final Set<String> _badIds = <String>{};
  final Map<int, int> _altTries = <int, int>{};
  String _handledErrFor = '';
  int _embedFails = 0;
  Duration _embedPos = Duration.zero;
  Duration? _resumeAt; // posición pendiente al restaurar la cola
  int _resumeIdx = -1; // canción a la que pertenece _resumeAt
  Timer? _saveTimer;
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepEndOfSong = false;

  // ---- Vigilante: la música debe sonar (fuera de la app / pantalla apagada).
  /// El usuario quiere que suene (se apaga al pausar, detener, dormir o
  /// terminar la cola).
  bool _wantPlay = false;
  /// Llamada u otra app con audio: no pelear por el sonido.
  bool _interrupted = false;
  /// Cuándo empezó la interrupción (para no esperar para siempre).
  DateTime? _interruptedAt;
  /// La interrupción parece una llamada: se sondea si ya terminó.
  bool _callWait = false;
  bool _probing = false;
  Duration _wdLastPos = Duration.zero;
  int _wdStuck = 0;
  bool _wdAwayLogged = false;
  // ignore: unused_field
  Timer? _watchdog; // mantiene vivo el vigilante de atascos
  bool _radio = false; // sonando una emisora en vivo con just_audio

  // ---- Volumen suave: fundido entre canciones y al apagar con el temporizador.
  double _sleepVol = 1, _edgeVol = 1, _rampVol = 1, _appliedVol = 1;
  double _duckVol = 1; // el locutor habla: la música baja
  bool _fadeIn = false;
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
    _duckVol = on ? 0.22 : 1;
    _applyVol();
  }

  /// Despertador: el volumen empieza bajo y sube hasta el máximo en [d].
  void rampUp(Duration d) {
    _rampTimer?.cancel();
    _rampVol = 0.4;
    _applyVol();
    final start = DateTime.now();
    _rampTimer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      final f = DateTime.now().difference(start).inMilliseconds /
          d.inMilliseconds;
      _rampVol = f >= 1 ? 1 : 0.4 + 0.6 * f;
      _applyVol();
      if (f >= 1) t.cancel();
    });
  }

  StreamSubscription<IcyMetadata?>? _icySub;

  // ------------------------------------------------------------------ init

  Future<void> _init() async {
    await BadVideos.load();
    _badIds.addAll(BadVideos.ids);
    final eb = EmbedBridge.instance;
    eb.onPlaying = (p) {
      // Suena la radio o un archivo: un aviso tardío del video (o el video
      // arrancando por la insistencia de «play») no debe pisar el estado,
      // y el video no debe sonar encima.
      if (!_useEmbed || _radio) {
        if (p) {
          eb.stopNudge();
          unawaited(eb.pause());
        }
        return;
      }
      if (p) _chainSkips = 0;
      // Con «Ver video», una pausa en el propio video es tuya: el vigilante
      // no debe reanudarla. Solo con la app a la vista: fuera de ella la
      // pausa la hace Android al ocultar la ventana, y tomarla como tuya
      // soltaba el servicio en primer plano y Android congelaba la app.
      final life = WidgetsBinding.instance.lifecycleState;
      if (!p &&
          eb.slot.value != null &&
          eb.state == yt.PlayerState.paused &&
          !_interrupted &&
          (life == null || life == AppLifecycleState.resumed)) {
        _wantPlay = false;
      }
      _embedPlaying = p;
      _s.playing.add(p);
      _broadcast();
    };
    eb.onTick = (pos, dur) {
      _embedPos = pos;
      // Con radio o MP3 el video oculto sigue informando su posición:
      // no debe pisar la barra ni la duración de lo que suena.
      if (!_useEmbed || _radio) return;
      eb.fadeInSecs = FadePrefs.inMs / 1000;
      eb.fadeOutSecs = FadePrefs.outMs / 1000;
      if (_embedPlaying) _edgeFade(pos, dur ?? _s.duration.valueOrNull);
      if (!_resolving) {
        _s.position.add(pos);
        if (dur != null && _s.duration.valueOrNull != dur) {
          _s.duration.add(dur);
          if (_index >= 0 &&
              _index < _songs.length &&
              dur.inSeconds > 0 &&
              (_songs[_index].durationMs - dur.inMilliseconds).abs() > 1500) {
            _songs[_index] = _songs[_index].withDuration(dur);
            _scheduleSave();
          }
          final item = mediaItem.value;
          if (item != null) mediaItem.add(item.copyWith(duration: dur));
        }
      }
    };
    // Se guarda en un campo para poder cancelarlo (antes quedaba suelto).
    _embedSaveTimer?.cancel();
    // Cada 45 s (antes 20): menos escrituras a disco; al pausar o salir
    // también se guarda.
    _embedSaveTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (_embedPlaying || (_wantPlay && !_radio && _player.playing)) {
        _savePos();
      }
    });
    eb.onEnded = () {
      // Terminó el video anterior mientras se busca el siguiente, o ya
      // suena otra cosa: no es el final de lo que se escucha.
      if (_resolving || !_useEmbed || _radio) return;
      if (_sleepEndOfSong) {
        _clearSleep();
        _wantPlay = false;
        unawaited(StopLog.record(
            'El temporizador de dormir apagó la música (al terminar la canción).'));
        EmbedBridge.instance.pause();
        return;
      }
      final rep = _s.repeat.value;
      if (rep == 2 && _index >= 0) {
        EmbedBridge.instance.rearm();
        EmbedBridge.instance.seek(Duration.zero);
        EmbedBridge.instance.play();
      } else if (hasNextTrack) {
        _startAt(_index + 1);
      } else if (rep == 1 && _songs.isNotEmpty) {
        _startAt(0);
      } else {
        // Terminó la cola: si se puede, sigue con música parecida.
        _tryContinue().then((ok) {
          if (ok) return;
          _wantPlay = false;
          _embedPlaying = false;
          _s.playing.add(false);
          _broadcast();
        });
      }
    };
    eb.onError = (m) => _onEmbedError(m);
    _watchdog = Timer.periodic(const Duration(seconds: 4), (_) => _checkStall());
    try {
      final session = await AudioSession.instance;
      await session.configure(AudioSessionConfiguration.music());
      // Llamadas y otras apps: el video de YouTube no pausa solo; se hace
      // aquí y se reanuda al terminar la interrupción.
      // Al sonar, el estado «Cargando…» desaparece solo.
      _s.playing.listen((p) {
        if (p && _s.status.valueOrNull != null) _s.status.add(null);
      });
      session.interruptionEventStream.listen((e) {
        // Videos de YouTube: el propio video pide el sonido y eso llega aquí
        // como si fuera una llamada (la pausaba sin parar). Para ellos las
        // llamadas las detecta el vigilante (ver _checkStall).
        if (!_radio) return;
        if (e.begin) {
          // «unknown» = otra app tomó el sonido para siempre.
          if (e.type == AudioInterruptionType.duck) return;
          if (e.type == AudioInterruptionType.unknown) {
            // En radio sí es otra app (Spotify, un video): pausar normal.
            if (_radio && _wantPlay) unawaited(pause());
            return;
          }
          if (!_wantPlay) return;
          _markCall();
          if (_radio) {
            unawaited(_player.pause());
          } else if (_useEmbed) {
            unawaited(EmbedBridge.instance.pause());
          }
        } else if (_interrupted) {
          // Terminó la llamada: Android a veces avisa y a veces no; si no
          // avisa, el vigilante lo descubre (ver _checkStall).
          unawaited(_resumeAfterCall());
        }
      });
      // Audífonos desconectados: pausar (no seguir por el parlante).
      session.becomingNoisyEventStream.listen((_) {
        if (_wantPlay) unawaited(pause());
      });
    } catch (e) { AppLog.w('audio_handler', e); }

    _player.playbackEventStream.listen(
      (_) => _broadcast(),
      onError: (Object e, StackTrace st) => _recover(),
    );
    _player.playingStream.listen((p) {
      if (_useEmbed && !_radio) return;
      _s.playing.add(p);
      _broadcast();
    });
    _player.positionStream.listen((p) {
      if (!_resolving && !_radio) _s.position.add(p);
      // Archivo guardado: el fundido de entrada/salida también (antes se
      // quedaba al 30 % porque solo lo subía el video).
      if (!_useEmbed && !_radio && _player.playing) {
        _edgeFade(p, _player.duration);
      }
    });
    _player.durationStream.listen((d) {
      if (_radio) return; // la radio no tiene duración
      _s.duration.add(d);
      final item = mediaItem.value;
      if (d != null && item != null && item.duration != d) {
        mediaItem.add(item.copyWith(duration: d));
      }
    });
    _player.processingStateStream.listen((st) {
      if (st == ProcessingState.completed && !_resolving && !_radio) {
        // Igual que con YouTube: «dormir al terminar» y «repetir canción».
        if (_sleepEndOfSong) {
          _clearSleep();
          _wantPlay = false;
          unawaited(StopLog.record(
              'El temporizador de dormir apagó la música (al terminar la canción).'));
          unawaited(_player.pause());
          unawaited(_player.seek(Duration.zero));
          return;
        }
        if (_s.repeat.value == 2 && _index >= 0) {
          unawaited(_player.seek(Duration.zero));
          unawaited(_player.play());
          return;
        }
        if (hasNextTrack) {
          _startAt(_index + 1);
        } else if (_s.repeat.value == 1 && _songs.isNotEmpty) {
          _startAt(0);
        } else {
          _tryContinue().then((ok) {
            if (ok) return;
            _player.pause();
            _player.seek(Duration.zero);
          });
        }
      }
    });
  }

  bool get hasNextTrack => _index >= 0 && _index + 1 < _songs.length;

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
  /// siguiente (hasta [_maxConsecutiveFailures] seguidas).
  bool _useEmbed = true;
  int _audioFails = 0; // fallos seguidos de solo audio en esta sesión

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

  void _broadcast() {
    final playing =
        _useEmbed && !_radio ? _embedPlaying : _player.playing;
    // El truco de «sigo visible» (MainActivity) solo mientras un video
    // debe sonar: en pausa, radio o MP3 no despierta al teléfono.
    EmbedBridge.instance.setWanted(_useEmbed && !_radio && _wantPlay);
    // Para Android, mientras quieras música (cambio de canción, búsqueda o
    // carga), la app sigue «sonando»: así el servicio en primer plano no se
    // cae y HyperOS no congela la app entre canciones.
    final keep = playing ||
        (_useEmbed && !_radio && _wantPlay) ||
        // Entre MP3 o mientras conecta la radio tampoco se suelta.
        (_wantPlay && _resolving) ||
        // En llamada: la notificación sigue para poder reanudar al colgar.
        (_interrupted && _wantPlay);
    final ps = _useEmbed && !_radio
        ? ProcessingState.ready
        : _player.processingState;
    final busy = _resolving ||
        ps == ProcessingState.loading ||
        ps == ProcessingState.buffering;
    _s.loading.add(busy);

    final AudioProcessingState aps;
    if (_resolving) {
      aps = AudioProcessingState.loading;
    } else {
      aps = const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[ps]!;
    }

    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (keep) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: _radio
          ? const <MediaAction>{}
          : const {
              MediaAction.seek,
              MediaAction.seekForward,
              MediaAction.seekBackward,
            },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: aps,
      playing: keep,
      updatePosition: _radio
          ? Duration.zero
          : (_useEmbed ? _embedPos : _player.position),
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _index < 0 ? null : _index,
    ));
  }

  // ------------------------------------------------- Controles (AudioHandler)

  @override
  Future<void> play() async {
    _wantPlay = true;
    _interrupted = false;
    _callWait = false;
    _interruptedAt = null;
    _wdStuck = 0;
    if (_radio) {
      // En vivo: reconecta en vez de reanudar lo que quedó en el búfer.
      if (_index >= 0 && !_resolving) return _startRadio(_index);
      return;
    }
    if (_useEmbed) {
      // Antes de dar play: que Android vuelva a mostrar el video oculto.
      EmbedBridge.instance.setWanted(true);
      if (_index >= 0 &&
          !_resolving &&
          (_songs[_index].videoId.isEmpty ||
              EmbedBridge.instance.controller == null)) {
        _embedFails = 0;
        return _startAt(_index);
      }
      return EmbedBridge.instance.play();
    }
    if (_index >= 0 &&
        !_resolving &&
        _player.processingState == ProcessingState.idle) {
      await _startAt(_index);
      return;
    }
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    unawaited(_player.play());
  }

  @override
  Future<void> pause() async {
    _wantPlay = false;
    _interrupted = false;
    _callWait = false;
    if (_radio) return _player.pause();
    if (_useEmbed) {
      _scheduleSave(); // guarda la posición al pausar
      return EmbedBridge.instance.pause();
    }
    await _player.pause();
    unawaited(_savePos()); // MP3: también recuerda el segundo
  }

  @override
  Future<void> stop() async {
    _wantPlay = false;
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
    if (_useEmbed) {
      await EmbedBridge.instance.seek(position);
      _s.position.add(position);
      return;
    }
    await _player.seek(position);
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
    if (_useEmbed) {
      if (_embedPos > const Duration(seconds: 3) || !hasPreviousTrack) {
        await EmbedBridge.instance.seek(Duration.zero);
        return;
      }
      await _startAt(_index - 1);
      return;
    }
    if (_player.position > const Duration(seconds: 3) || !hasPreviousTrack) {
      await _player.seek(Duration.zero);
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
    if (i < 0 || i >= _songs.length || i == _index) return;
    _songs.removeAt(i);
    if (i < _index) _index--;
    _s.currentIndex.add(_index);
    _publishQueue();
  }

  /// [to] como lo entrega ReorderableListView (antes de quitar el elemento).
  void qMove(int from, int to) {
    _resumeAt = null; // la cola cambió: el segundo guardado ya no aplica
    if (from < 0 || from >= _songs.length) return;
    if (to > from) to--;
    to = to.clamp(0, _songs.length - 1);
    if (from == to) return;
    final s = _songs.removeAt(from);
    _songs.insert(to, s);
    if (from == _index) {
      _index = to;
    } else if (from < _index && to >= _index) {
      _index--;
    } else if (from > _index && to <= _index) {
      _index++;
    }
    _s.currentIndex.add(_index);
    _publishQueue();
  }

  void qPlayNext(Song s) {
    _resumeAt = null; // la cola cambió: el segundo guardado ya no aplica
    if (_songs.isEmpty) {
      playQueue([s], 0);
      return;
    }
    _songs.insert(_index + 1, s);
    _publishQueue();
  }

  void qAdd(Song s) {
    if (_songs.isEmpty) {
      playQueue([s], 0);
      return;
    }
    _songs.add(s);
    _publishQueue();
  }

  /// Baraja solo lo que viene después de la canción actual.
  void qShuffle() {
    if (_index < 0 || _index + 1 >= _songs.length) return;
    _beforeShuffle = _songs.sublist(_index + 1);
    final rest = _songs.sublist(_index + 1)..shuffle();
    _songs = [..._songs.sublist(0, _index + 1), ...rest];
    _publishQueue();
  }

  /// Lo que seguía antes del último «Aleatorio» (para Deshacer).
  List<Song>? _beforeShuffle;

  /// Deshace el último «Aleatorio» (si la cola no cambió de tamaño).
  void qUnshuffle() {
    final b = _beforeShuffle;
    _beforeShuffle = null;
    if (b == null || _index < 0 || _songs.length - _index - 1 != b.length) {
      return;
    }
    _songs = [..._songs.sublist(0, _index + 1), ...b];
    _publishQueue();
  }

  void setRepeat(int mode) => _s.repeat.add(mode.clamp(0, 2));

  // --------------------------------------------- Temporizador para dormir

  static String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  /// [d] null y endOfSong false = apagar.
  void setSleep(Duration? d, {bool endOfSong = false}) {
    _clearSleep();
    if (endOfSong) {
      _sleepEndOfSong = true;
      _s.sleepLabel.add('Al terminar la canción');
      return;
    }
    if (d == null) return;
    _sleepAt = DateTime.now().add(d);
    _s.sleepLabel.add(_fmt(d));
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final at = _sleepAt;
      if (at == null) {
        t.cancel();
        return;
      }
      final left = at.difference(DateTime.now());
      if (left <= Duration.zero) {
        unawaited(StopLog.record('El temporizador de dormir apagó la música.'));
        // Pausa ya en silencio y luego deja el volumen normal para mañana.
        pause().whenComplete(() {
          Future<void>.delayed(const Duration(milliseconds: 600), _clearSleep);
        });
        t.cancel();
        _sleepAt = null;
      } else {
        // Últimos 30 s: baja el volumen poco a poco.
        if (left.inSeconds < 30) {
          _sleepVol = left.inMilliseconds / 30000;
          _applyVol();
        }
        _s.sleepLabel.add(_fmt(left));
      }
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
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final list = [
        for (final e in (j['s'] as List))
          Song.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
      if (list.isEmpty) return;
      _songs = list;
      var i = ((j['i'] as num?)?.toInt() ?? 0).clamp(0, list.length - 1);
      var p = Duration(seconds: (j['p'] as num?)?.toInt() ?? 0);
      var dd = (j['d'] as num?)?.toInt();
      // La posición más reciente va aparte (se guarda sin la cola).
      try {
        final pr = await FileStore.read('queue_pos_v1');
        if (pr != null) {
          final q = jsonDecode(pr) as Map<String, dynamic>;
          final qi = (q['i'] as num?)?.toInt() ?? -1;
          if (qi >= 0 &&
              qi < list.length &&
              q['k'] == '${list[qi].videoId}|${list[qi].title}') {
            i = qi;
            p = Duration(seconds: (q['p'] as num?)?.toInt() ?? 0);
            dd = (q['d'] as num?)?.toInt() ?? dd;
          }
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
    // Si no está sonando, cerrar el servicio al quitar la app de recientes.
    // La radio suena con just_audio aunque _useEmbed siga activo.
    final playing =
        (_useEmbed && !_radio) ? _embedPlaying : _player.playing;
    if (!playing) await stop();
  }
}
