import '../../widgets/liquid_glass.dart';
import '../../widgets/melt_play_icon.dart';
import '../../widgets/recognize_sheet.dart';
import '../../services/auto_save.dart';
import '../../widgets/download_action.dart';
import '../../services/download_service.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/scheduler.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../models/song.dart';
import '../../services/auto_continue.dart';
import '../../services/cover_color.dart';
import '../skipped/skipped_dialog.dart';
import '../../services/embed_bridge.dart';
import '../../services/share_service.dart';
import '../../services/track_info_service.dart';
import '../../services/block_service.dart';
import '../../widgets/add_to_playlist.dart';
import '../../widgets/cover_art.dart';
import '../../services/mix_service.dart';
import '../../services/dj_voice.dart';
import '../rehearsal/rehearsal_sheet.dart';
import '../../services/playback_service.dart';
import '../../widgets/rock_decor.dart';
import '../../theme/app_theme.dart';
import '../../widgets/favorite_button.dart';
import '../../widgets/music_card.dart';
import '../../widgets/lyrics_view.dart';
import '../../widgets/mini_player.dart';
import '../../widgets/card_share.dart';
import '../../widgets/pressable.dart';
import '../../widgets/sleep_wake_sheet.dart';
import '../artist/artist_screen.dart';
import '../eq/eq_screen.dart';
import '../../services/playback_ui.dart';
import '../../widgets/player_route.dart';
import '../../widgets/swipe_change.dart';
import '../../services/radio_service.dart';
import '../../services/radio_now.dart';
import '../../services/artist_info_service.dart';
import '../../services/help_settings.dart';
import '../../core/format.dart';
import '../../services/cast_service.dart';
import '../../widgets/cast_sheet.dart';
import '../../services/app_log.dart';
import 'player_viewmodel.dart';
import '../../core/app_navigator.dart';
import '../../widgets/radio_play.dart';
import '../../widgets/scroll_sheet.dart';
import '../../theme/swatch.dart';

part 'widgets/player_painters.dart';
part 'widgets/player_radio.dart';
part 'widgets/player_queue.dart';
part 'widgets/player_actions.dart';
part 'widgets/player_cards.dart';
part 'widgets/player_layout.dart';
part 'widgets/player_controls.dart';
part 'widgets/player_cover.dart';

/// Pantalla de reproducción inmersiva. Lee todo de [PlaybackUi].
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

/// Los gestos, el video y las animaciones viven aquí; la carátula, los
/// datos de la canción y el color salen de player_viewmodel.dart.
class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with TickerProviderStateMixin {
  /// Deslizar la portada (o el disco) a los lados cambia de canción.
  /// true mientras la portada se anima sola (salir, entrar o volver).
  bool _swipeAnim = false;

  /// ¿La emisora que suena está guardada? (se consulta al abrir el menú).
  bool _stationSaved = false;

  /// setState para los métodos que viven en las extensiones (part).
  void _rebuild(VoidCallback fn) => setState(fn);

  final PlaybackUi pb = PlaybackUi.instance;
  double? _drag;
  final GlobalKey _slotKey = GlobalKey();
  // Medir en cada cuadro que YA se dibuja (no pide cuadros nuevos: antes un
  // Ticker forzaba 60–120 cuadros por segundo con el video a la vista).
  bool _measuring = false;
  late final AnimationController _spin;
  /// Arrastre hacia abajo para cerrar (en dp).
  double _pull = 0;
  /// Arrastre lateral de la portada para cambiar de canción.
  double _swipe = 0;
  /// Último bloque de 10 s al arrastrar la barra (para el «clic» háptico).
  int _dragTick = -1;
  /// Título largo abierto en varios renglones.
  bool _titleOpen = false;
  /// Arrastre hacia abajo acumulado al tope de una lista (letra, radio).
  double _overPull = 0;

  /// En zonas con scroll: arrastrar hacia abajo estando ya arriba del todo
  /// también cierra el reproductor.
  Widget _pullToClose(Widget child) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
          _overPull -= n.overscroll;
          if (_overPull > 80) {
            _overPull = 0;
            Navigator.of(context).maybePop();
          }
        } else if (n is ScrollEndNotification) {
          _overPull = 0;
        }
        return false;
      },
      child: child,
    );
  }
  /// «Ver video»: muestra el reproductor de YouTube (visible, ≥ 200 dp)
  /// en lugar de la portada.
  static bool _showVideo = false;
  // Amplificador arranca en el tocadiscos; los demás, en la portada.
  bool _disc = AppLook.amp;
  bool _lyrics = false;
  TrackInfo? _info;

  /// Color de la carátula, aclarado para que se lea sobre fondo oscuro.
  /// Tiñe el botón de play, la barra de progreso y las ondas.
  Color _accent = AppColors.red;

  /// Carátula validada (vacía = se muestra el recorte del video).
  String _art = '';

  void _ensureInfo(Song song) {
    final t = ref.watch(playerTrackProvider(song));
    _art = t.art;
    _info = t.info;
  }

  void _ensureAccent(Song song) {
    // El color sale de la carátula que se ve (la de Deezer si ya llegó).
    final c = ref.watch(playerAccentProvider(PlayerLogic.accentUrl(song, _art)));
    if (c != null) _accent = _style.saturation == 1 ? c : PlayerLogic.saturate(c, _style.saturation);
  }

  /// Aspecto según el sonido de lo que suena (metal más oscuro, acústico
  /// más claro y con la letra abierta).
  SoundStyle _style = SoundStyle.normal;

  /// Canción para la que ya se abrió la letra sola (una vez por canción).
  String _lyricsAutoFor = '';

  void _ensureStyle(Song song) {
    _style = ref.watch(soundStyleProvider);
    if (!_style.lyricsFirst || song.isRadio) return;
    final key = '${song.artist}|${song.title}';
    if (key == _lyricsAutoFor) return;
    _lyricsAutoFor = key;
    _lyrics = true;
  }


  @override
  void initState() {
    super.initState();
    // El ticker y el temporizador solo corren con el video a la vista: sin
    // video no hay nada que medir y así no se redibuja sin parar.
    SchedulerBinding.instance.addPersistentFrameCallback((_) {
      if (!_measuring || !mounted) return;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_measuring && mounted) _measure();
      });
    });
    _spin = AnimationController(
        vsync: this, duration: const Duration(seconds: 14));
    pb.playing.addListener(_onPlaying);
    pb.song.addListener(_onSongVideo);
    EmbedBridge.instance.videoViewAllowed.addListener(_onVideoAllowed);
    _syncAnim();
    if (_showVideo) _startMeasure();
    // Consejo de una sola vez: el gesto de la cola no se ve.
    HelpSettings.tipSeen('player_cola_gesto').then((seen) {
      if (seen || !mounted) return;
      Future.delayed(const Duration(seconds: 2), () {
        // Solo con una canción (no con la radio); si no, sale otra vez.
        if (!mounted || pb.song.value?.isRadio != false) return;
        HelpSettings.markTip('player_cola_gesto', true);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            persist: false,
            content: Text('Consejo: desliza hacia arriba para ver la cola.')));
      });
    });
  }

  void _startMeasure() {
    _measuring = true;
    _measureTimer ??= Timer.periodic(
        const Duration(milliseconds: 150), (_) { if (mounted) _measure(); });
  }

  void _stopMeasure() {
    _measuring = false;
    _measureTimer?.cancel();
    _measureTimer = null;
    EmbedBridge.instance.slot.value = null;
  }

  /// Con el video a la vista, al cambiar de canción se vuelve a pintar.
  void _onSongVideo() {
    if (!_showVideo) return;
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _showVideo) EmbedBridge.instance.reshowVideo();
    });
  }

  /// Pasaste de Wi-Fi a datos con «Video» a la vista: vuelve a Portada (la
  /// música sigue).
  void _onVideoAllowed() {
    if (!EmbedBridge.instance.videoViewAllowed.value && _showVideo && mounted) {
      if (EmbedBridge.instance.fullscreen.value) _exitFullscreen();
      _setVideo(false);
    }
  }

  void _setVideo(bool on) {
    setState(() => _showVideo = on);
    if (on) {
      _disc = false;
      _startMeasure();
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted && _showVideo) EmbedBridge.instance.reshowVideo();
      });
    } else {
      _stopMeasure();
    }
  }

  void _sleepSheet() => showSleepWakeSheet(context);

  /// Sistema pidió menos animaciones: disco, ondas y fondo quedan quietos.
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = AppMotion.reduced(context);
    if (r != _reduced) {
      _reduced = r;
      _syncAnim();
    }
  }

  void _syncAnim() {
    // Solo el disco gira (y solo en la vista Disco); la portada queda quieta.
    if (pb.playing.value && !_reduced && _disc) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
    }
  }

  /// Al sonar o pausar: disco, portada (escala) y vúmetro se actualizan.
  void _onPlaying() {
    _syncAnim();
    if (mounted) setState(() {});
  }

  Timer? _measureTimer;

  void _measure() {
    // El video solo se ve con el reproductor arriba (sin Letra, hojas ni
    // menús encima); si no, vuelve fuera de pantalla.
    final top = ModalRoute.of(context)?.isCurrent ?? true;
    if (!_showVideo || _lyrics || !top || (pb.song.value?.isRadio ?? false)) {
      if (EmbedBridge.instance.slot.value != null) {
        EmbedBridge.instance.slot.value = null;
      }
      return;
    }
    final ro = _slotKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.attached && ro.hasSize) {
      final r = ro.localToGlobal(Offset.zero) & ro.size;
      if (EmbedBridge.instance.slot.value != r) {
        EmbedBridge.instance.slot.value = r;
      }
    } else if (EmbedBridge.instance.slot.value != null) {
      EmbedBridge.instance.slot.value = null; // sin hueco: fuera de pantalla
    }
  }

  @override
  void dispose() {
    _measureTimer?.cancel();
    pb.playing.removeListener(_onPlaying);
    pb.song.removeListener(_onSongVideo);
    EmbedBridge.instance.videoViewAllowed.removeListener(_onVideoAllowed);
    _spin.dispose();
    _measuring = false;
    EmbedBridge.instance.slot.value = null;
    if (EmbedBridge.instance.fullscreen.value) {
      EmbedBridge.instance.fullscreen.value = false;
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  static String _fmt(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
    return '$m:$ss';
  }

  Widget _background(Song? song) {
    // Cristal: las mismas manchas con el color de la carátula que en Inicio,
    // más grandes detrás de la portada (siguen solas a la canción).
    if (context.look.glass) return const LiquidBackdrop(bloom: 1.3);
    // Minimal: fondo liso.
    if (!context.look.coverTint) return ColoredBox(color: context.palette.bg);
    final url = song?.image ?? '';
    return Stack(
      fit: StackFit.expand,
      children: [
        FutureBuilder<Color?>(
          future: CoverColor.of(url),
          initialData: CoverColor.peek(url),
          builder: (context, snap) {
            // Color de la carátula oscurecido; sin carátula, el del estilo.
            final base = snap.data == null
                ? context.look.backdrop
                : _style.tint(Color.lerp(snap.data, context.palette.bg, 0.25)!,
                    context.palette.bg);
            return TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: base),
              duration: const Duration(milliseconds: 600),
              builder: (context, c, _) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c ?? context.look.backdrop, context.palette.bg],
                  ),
                ),
              ),
            );
          },
        ),
        // Una sola imagen pequeña ya desenfocada y quieta (antes «respiraba»
        // y se redibujaba en cada fotograma).
        if (url.isNotEmpty && context.look.blurBackdrop)
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40),
            child: Opacity(
              opacity: 0.35,
              child: SavedImage(url, cacheWidth: 64),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                context.palette.bg.withValues(alpha: 0.25),
                context.palette.bg.withValues(alpha: 0.75),
                context.palette.bg,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Los datos de la canción se escuchan también aquí (no solo dentro del
    // ValueListenableBuilder) para no soltarlos al redibujar.
    final cur = pb.song.value;
    if (cur != null) {
      _ensureInfo(cur);
      _ensureStyle(cur);
      _ensureAccent(cur);
    }
    // «Atrás» con la letra abierta vuelve a la portada (no cierra todo); con
    // el video en pantalla completa, sale de la pantalla completa.
    return ValueListenableBuilder<bool>(
      valueListenable: EmbedBridge.instance.fullscreen,
      builder: (context, full, child) => PopScope(
        canPop: !_lyrics && !full,
        onPopInvokedWithResult: (did, _) {
          if (did) return;
          if (EmbedBridge.instance.fullscreen.value) {
            _exitFullscreen();
          } else if (_lyrics) {
            setState(() => _lyrics = false);
          }
        },
        child: child!,
      ),
      child: _page(context),
    );
  }

  /// Video en pantalla completa y horizontal. La música no se corta: es el
  /// mismo reproductor, solo cambia de tamaño (ver EmbedOverlay).
  void _enterFullscreen() {
    EmbedBridge.instance.fullscreen.value = true;
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _exitFullscreen() {
    EmbedBridge.instance.fullscreen.value = false;
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  double _up = 0;

  Widget _page(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: GestureDetector(
        // Arrastrar hacia abajo en cualquier zona libre: la pantalla sigue
        // al dedo y se cierra al pasar 120 dp o con un gesto rápido.
        behavior: HitTestBehavior.translucent,
        // Hacia arriba: se asoma la cola (como en YouTube Music).
        onVerticalDragUpdate: (d) {
          if (_pull == 0 && d.delta.dy < 0) {
            _up -= d.delta.dy;
            return;
          }
          setState(() => _pull = math.max(0, _pull + d.delta.dy));
        },
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          final up = _up;
          _up = 0;
          if (_pull == 0 && (up > 80 || v < -700)) {
            final s = pb.song.value;
            if (s != null && !s.isRadio && !_lyrics) _showQueue(context);
            return;
          }
          if (_pull > 120 || v > 700) {
            Navigator.of(context).maybePop();
          } else {
            setState(() => _pull = 0);
          }
        },
        onVerticalDragCancel: () {
          _up = 0;
          setState(() => _pull = 0);
        },
        child: AnimatedContainer(
          duration: _pull == 0
              ? AppMotion.of(context, AppMotion.base)
              : Duration.zero,
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _pull, 0),
          child: Opacity(
            opacity: (1 - _pull / (h * 1.2)).clamp(0.4, 1.0),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ValueListenableBuilder<Song?>(
                    valueListenable: pb.song,
                    builder: (context, s, _) {
                      return AnimatedSwitcher(
                        duration: AppMotion.reduced(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 500),
                        child: KeyedSubtree(
                          // Cristal: el fondo cambia de color solo, sin
                          // rehacerse en cada canción.
                          key: ValueKey<String>(
                              context.look.glass ? 'cristal' : s?.image ?? ''),
                          child: _background(s),
                        ),
                      );
                    },
                  ),
                ),
                if (context.look.tolex)
                  const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 120,
                      child: IgnorePointer(child: TolexTexture())),
                SafeArea(
                  child: ValueListenableBuilder<Song?>(
                    valueListenable: pb.song,
                    builder: (context, s, _) {
                      if (s == null) return _empty(context);
                      return _content(context, s);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    return Column(
      children: [
        _topBar(context),
        Expanded(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No hay nada en reproducción.\nElige una canción para empezar.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.textDim, height: 1.4),
              ),
            ),
          ),
        ),
      ],
    );
  }


  /// Etiqueta en 1 o 2 renglones, cortando solo entre palabras.
  static List<String> _labelLines(String label) {
    final w = label.trim().split(RegExp(r'\s+'));
    if (w.length < 2) return [label.trim()];
    // Dos renglones lo más parejos posible («Al terminar / la canción»).
    var best = 1, diff = 1 << 30;
    for (var i = 1; i < w.length; i++) {
      final d = (w.take(i).join(' ').length - w.skip(i).join(' ').length).abs();
      if (d < diff) {
        diff = d;
        best = i;
      }
    }
    return [w.take(best).join(' '), w.skip(best).join(' ')];
  }


  void _showSkipped() => showSkippedDialog(context);


}
