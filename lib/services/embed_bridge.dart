import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'app_log.dart';
import 'cut_diag.dart';


/// Puente con el reproductor oficial de YouTube (IFrame). El WebView vive
/// en un overlay global (ver app.dart) para que siga sonando al cerrar la
/// pantalla del reproductor. Solo funciona con la pantalla encendida.
class EmbedBridge {
  EmbedBridge._();
  static final EmbedBridge instance = EmbedBridge._();

  YoutubePlayerController? controller;
  StreamSubscription<YoutubePlayerValue>? _sub;
  String _videoId = '';
  PlayerState _last = PlayerState.unknown;
  PlayerState get state => _last;

  /// Rectángulo (coordenadas globales) donde se muestra el video; null = oculto.
  final ValueNotifier<Rect?> slot = ValueNotifier<Rect?>(null);
  final ValueNotifier<bool> fullscreen = ValueNotifier<bool>(false);

  /// Si la vista «Video» del reproductor se puede elegir ahora. Con datos
  /// móviles se oculta (a la vista, YouTube sube la calidad y se salta el
  /// ahorro), salvo que se permita en Ajustes › Almacenamiento. Lo
  /// actualiza DataSaver.checkVideoSize.
  final ValueNotifier<bool> videoViewAllowed = ValueNotifier<bool>(true);

  /// YouTube bloqueó el video que está cargado. Mientras sea true, el
  /// reproductor tapa la página de error de YouTube (en inglés y con
  /// código) con un aviso propio. Vuelve a false al cargar otro video.
  final ValueNotifier<bool> blocked = ValueNotifier<bool>(false);

  void Function()? onEnded;
  void Function(String message)? onError;
  /// Android pausó el video fuera de la app sin que nadie lo pidiera. El
  /// reproductor decide (si es una llamada no se reanuda). Sin él, se
  /// reanuda como antes.
  void Function()? onForeignPause;
  void Function(bool playing)? onPlaying;
  void Function(Duration position, Duration? duration)? onTick;
  Timer? _timer;
  Timer? _nudge;
  bool _endedFired = false;
  bool _errReported = false;

  /// Deja de insistir con «play» (pausa pedida o se pasó a radio/MP3).
  void stopNudge() {
    _nudge?.cancel();
    _nudge = null;
  }

  /// Carga [videoId] y reproduce.
  void rearm() => _endedFired = false;

  void load(String videoId, {double start = 0, bool autoplay = true}) {
    if (videoId.isEmpty) return;
    _videoId = videoId;
    _endedFired = false;
    _left = 999;
    _at = start;
    _errReported = false;
    blocked.value = false;
    if (_idle) {
      _idle = false;
      if (controller != null) _schedulePoll();
    }
    if (autoplay) {
      _startNudge();
    } else {
      stopNudge();
    }
    final c = controller;
    // El paquete solo borra el error al llegar a «playing»: sin esto el
    // error del video anterior se le achacaba al siguiente (y quedaba
    // marcado como malo para siempre).
    if (c != null && c.value.hasError) c.update(error: YoutubeError.none);
    if (c == null) {
      final nc = YoutubePlayerController.fromVideoId(
        videoId: videoId,
        autoPlay: autoplay,
        startSeconds: start > 0 ? start : null,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: false,
          playsInline: true,
        ),
      );
      controller = nc;
      // Sin el widget YoutubePlayer (ver EmbedOverlay) la página del
      // reproductor se carga aquí, después de registrar el script.
      unawaited(_keepVisible(nc).whenComplete(() async {
        try {
          // ignore: invalid_use_of_internal_member
          await nc.init();
        } catch (e) {
          AppLog.w('embed_bridge', e);
        }
      }));
      _sub = nc.listen(_onValue);
      _schedulePoll();
      _created.add(nc);
    } else {
      if (autoplay) {
        c.loadVideoById(videoId: videoId, startSeconds: start);
      } else {
        c.cueVideoById(videoId: videoId, startSeconds: start);
      }
    }
  }

  final StreamController<YoutubePlayerController> _created =
      StreamController<YoutubePlayerController>.broadcast();
  Stream<YoutubePlayerController> get created => _created.stream;

  static const MethodChannel _ch = MethodChannel('rockplay/capture');

  /// YouTube pausa el video en cuanto la página deja de verse (pantalla
  /// apagada o app en segundo plano). En Android se le hace creer que sigue
  /// visible: un script que corre al inicio de cada página, también dentro
  /// del iframe de youtube.com (ver MainActivity.kt, «keepVisible»).
  Future<void> _keepVisible(YoutubePlayerController c) async {
    try {
      final p = c.webViewController.platform;
      if (p is! AndroidWebViewController) return;
      final ok = await _ch.invokeMethod<bool>(
          'keepVisible', {'id': p.webViewIdentifier});
      AppLog.i('embed', ok == true
          ? 'Video en segundo plano: activado'
          : 'Video en segundo plano: este teléfono no lo admite');
    } catch (e) {
      AppLog.w('embed_bridge', e);
    }
  }

  void _onValue(YoutubePlayerValue v) {
    if (v.error == YoutubeError.none) {
      _errReported = false;
      if (blocked.value) blocked.value = false;
    } else if (!_errReported) {
      // Una sola vez por error (cada evento posterior lo repite).
      _errReported = true;
      blocked.value = true;
      onError?.call('YouTube no permite reproducir este video aquí (${v.error.name}).');
    }
    if (v.playerState != _last) {
      final life = WidgetsBinding.instance.lifecycleState;
      CutDiag.log('reproductor', '${_last.name} → ${v.playerState.name} (app ${life?.name ?? '?'})');
      if (life != null && life != AppLifecycleState.resumed) {
        // Diagnóstico: qué hace el video con la pantalla apagada.
        AppLog.i('embed', 'Fuera de la app (${life.name}): ${_last.name} → ${v.playerState.name}');
        final ours = _pausedAt != null &&
            DateTime.now().difference(_pausedAt!) < const Duration(seconds: 3);
        if (v.playerState == PlayerState.paused && !ours && _wanted != false) {
          // Lo pausó Android al ocultar la ventana: se muestra y sigue.
          CutDiag.log('app', 'pausa que nadie pidió');
          final h = onForeignPause;
          if (h != null) {
            h();
          } else {
            unawaited(_resume());
          }
        }
      }
      _last = v.playerState;
      onPlaying?.call(v.playerState == PlayerState.playing ||
          v.playerState == PlayerState.buffering);
      if (v.playerState == PlayerState.ended) _fireEnded();
      // Cambió el estado: el próximo intervalo de consulta también.
      if (controller != null) _schedulePoll();
    }
  }

  void _fireEnded() {
    if (_endedFired) return;
    _endedFired = true;
    onEnded?.call();
  }

  /// Con la pantalla apagada Android puede bloquear el autoplay del video
  /// siguiente: se insiste con "play" unos segundos hasta que suene.
  void _startNudge() {
    _nudge?.cancel();
    var tries = 0;
    _nudge = Timer.periodic(const Duration(milliseconds: 1500), (t) {
      tries++;
      // Hasta ~30 s (con la pantalla apagada YouTube tarda en dejar sonar).
      if (_last == PlayerState.playing || tries > 20) {
        t.cancel();
        return;
      }
      controller?.playVideo();
    });
  }

  double _left = 999; // segundos que faltan (última lectura)
  double _at = 0; // segundo actual (última lectura)
  int _lastLogged = -999;
  /// Ventanas de fundido (s): ahí se consulta rápido aunque esté apagada.
  double fadeInSecs = 0, fadeOutSecs = 3;
  /// Lo activa el bucle del ensayo: consulta cada medio segundo siempre.
  bool keepFast = false;

  /// Sonando o cargando (para no consultar al reproductor en pausa).
  bool get isActive =>
      _last == PlayerState.playing || _last == PlayerState.buffering;

  /// El temporizador se reprograma con el intervalo que toca (antes
  /// despertaba la app cada medio segundo aunque no consultara):
  /// - sonando y alguien mira, en un fundido o con bucle de ensayo: 0,5 s;
  /// - sonando con la pantalla apagada: 2 s;
  /// - en pausa: 3 s.
  /// - suena radio o un MP3 (video soltado): 60 s.
  Duration _nextDelay() => delayFor(
        idle: _idle,
        active: isActive,
        background:
            WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed,
        fading: _left <= fadeOutSecs + 3 || _at <= fadeInSecs + 3,
        keepFast: keepFast,
      );

  /// La parte sin estado de [_nextDelay] (para las pruebas).
  static Duration delayFor({
    required bool idle,
    required bool active,
    required bool background,
    required bool fading,
    required bool keepFast,
  }) {
    if (idle) return const Duration(seconds: 60);
    // En pausa fuera de la app: los cambios de estado igual llegan por
    // eventos; consultar cada 3 s solo gastaba batería.
    if (!active) return Duration(seconds: background ? 20 : 3);
    if (background && !fading && !keepFast) return const Duration(seconds: 2);
    return const Duration(milliseconds: 500);
  }

  /// Suena radio o un MP3: el video se detiene del todo (deja de bajar y
  /// de llenar su búfer) y las consultas pasan a una por minuto. Al cargar
  /// otro video ([load]) vuelve a lo normal.
  bool _idle = false;
  Future<void> release() async {
    _idle = true;
    _pausedAt = DateTime.now();
    stopNudge();
    try {
      await controller?.stopVideo();
    } catch (e) {
      AppLog.w('embed_bridge', e);
    }
    if (controller != null) _schedulePoll();
  }

  void _schedulePoll() {
    _timer?.cancel();
    _timer = Timer(_nextDelay(), () async {
      // Si el reproductor no responde, no se detienen las consultas.
      try {
        await _poll().timeout(const Duration(seconds: 4));
      } catch (e) { AppLog.w('embed_bridge', e); }
      if (controller != null) _schedulePoll();
    });
  }

  Future<void> _poll() async {
    final c = controller;
    if (c == null || _videoId.isEmpty) return;
    try {
      final t = await c.currentTime;
      final d = await c.duration;
      _left = d > 0 ? d - t : 999;
      _at = t;
      onTick?.call(Duration(milliseconds: (t * 1000).round()),
          d > 0 ? Duration(milliseconds: (d * 1000).round()) : null);
      // Respaldo: si el evento "terminó" no llega (pantalla apagada),
      // se detecta por la posición.
      if (d > 5 && t >= d - 0.6) _fireEnded();
      final life = WidgetsBinding.instance.lifecycleState;
      if (life != null && life != AppLifecycleState.resumed) {
        // Si Android recreó la pantalla, Kotlin volvió a «quiero video»:
        // en pausa se le recuerda que no (si no, su bucle gasta batería).
        if (_wanted == false) {
          unawaited(_ch.invokeMethod<bool>('videoWanted', {'on': false}).catchError(
              (Object e) => false));
        }
        // Diagnóstico: ¿avanza el video con la pantalla apagada?
        final sec = t.floor();
        if ((sec - _lastLogged).abs() >= 30) {
          _lastLogged = sec;
          AppLog.i('embed', 'Fuera de la app: ${_last.name} en $sec s de ${d.floor()} s');
        }
      }
    } catch (e) { AppLog.w('embed_bridge', e); }
  }

  bool? _wanted;

  /// Le dice a Android si hay un video que debe sonar: el aviso de
  /// «sigo visible» cada segundo fuera de la app solo corre entonces.
  void setWanted(bool on) {
    if (_wanted == on) return;
    _wanted = on;
    _ch.invokeMethod<bool>('videoWanted', {'on': on}).catchError((Object e) {
      AppLog.w('embed_bridge', e);
      return false;
    });
  }

  Future<void> play() async {
    CutDiag.log('app', 'pide play al video');
    await controller?.playVideo();
  }
  /// Cuándo se pidió la última pausa (para distinguirla de la de Android).
  DateTime? _pausedAt;
  Future<void> pause() async {
    CutDiag.log('app', 'pide pausa al video');
    _pausedAt = DateTime.now();
    stopNudge();
    await controller?.pauseVideo();
  }

  /// Vuelve a pintar el video (Android a veces lo deja negro al pasar de
  /// oculto a visible o al cambiar de canción).
  Future<void> reshowVideo() async {
    try {
      await _ch.invokeMethod<bool>('reshowVideo');
    } catch (e) {
      AppLog.w('embed_bridge', e);
    }
  }

  /// Android pausó el video al apagar la pantalla con la app abierta (el
  /// registro lo muestra en «inactive», antes de ocultar la ventana).
  /// Antes se esperaba 0,4 s antes de dar «play» y el corte duraba 1-2 s:
  /// ahora se da «play» de inmediato, a la vez que se vuelve a mostrar la
  /// ventana, y solo si sigue en pausa se repite a los 0,4 s.
  /// Reanuda tras una pausa de Android (lo llama el reproductor).
  Future<void> resumeNow() => _resume();

  Future<void> _resume() async {
    try {
      unawaited(_ch.invokeMethod<bool>('reshowVideo').catchError((Object e) {
        AppLog.w('embed_bridge', e);
        return false;
      }));
      await controller?.playVideo();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final mine = _pausedAt != null &&
          DateTime.now().difference(_pausedAt!) < const Duration(seconds: 3);
      if (_last == PlayerState.paused && !mine && _wanted != false) {
        await controller?.playVideo();
      }
    } catch (e) {
      AppLog.w('embed_bridge', e);
    }
  }
  /// 0–100. Lo usa el fundido entre canciones y el temporizador.
  Future<void> setVolume(int v) async {
    try {
      await controller?.setVolume(v.clamp(0, 100));
    } catch (e) { AppLog.w('embed_bridge', e); }
  }
  Future<void> seek(Duration p) async =>
      controller?.seekTo(seconds: p.inMilliseconds / 1000.0, allowSeekAhead: true);

  void dispose() {
    _timer?.cancel();
    _nudge?.cancel();
    _sub?.cancel();
    controller?.close();
  }
}
