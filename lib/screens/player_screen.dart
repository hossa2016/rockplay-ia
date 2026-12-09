import '../widgets/liquid_glass.dart';
import '../widgets/recognize_sheet.dart';
import '../services/auto_save.dart';
import '../widgets/download_action.dart';
import '../services/download_service.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'package:flutter/scheduler.dart';

import 'package:url_launcher/url_launcher.dart';

import '../models/song.dart';
import '../services/auto_continue.dart';
import '../services/cover_color.dart';
import 'settings_hub_screen.dart';
import '../services/embed_bridge.dart';
import '../services/share_service.dart';
import '../services/track_info_service.dart';
import '../services/block_service.dart';
import '../widgets/add_to_playlist.dart';
import '../widgets/cover_art.dart';
import '../services/mix_service.dart';
import '../services/dj_voice.dart';
import 'rehearsal_sheet.dart';
import 'pogo_screen.dart';
import '../services/playback_service.dart';
import '../services/music_mode.dart';
import '../widgets/rock_decor.dart';
import '../theme/app_theme.dart';
import '../widgets/favorite_button.dart';
import '../widgets/music_card.dart';
import '../widgets/lyrics_view.dart';
import '../widgets/mini_player.dart';
import '../widgets/card_share.dart';
import '../widgets/pressable.dart';
import '../widgets/sleep_wake_sheet.dart';
import 'artist_screen.dart';
import 'eq_screen.dart';
import 'radio_screen.dart';
import '../widgets/playback_ui.dart';
import '../widgets/player_route.dart';
import '../widgets/swipe_change.dart';
import '../services/radio_service.dart';
import '../services/radio_now.dart';
import '../services/artist_info_service.dart';
import '../widgets/nav_signals.dart';
import 'search_hub.dart';
import 'search_screen.dart';
import '../services/help_settings.dart';
import 'offline_screen.dart';
import '../services/cast_service.dart';
import '../widgets/cast_sheet.dart';
import '../services/app_log.dart';

part 'player/player_painters.dart';
part 'player/player_radio.dart';
part 'player/player_queue.dart';
part 'player/player_actions.dart';
part 'player/player_cards.dart';

/// Pantalla de reproducción inmersiva. Lee todo de [PlaybackUi].
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with TickerProviderStateMixin {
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
  String _infoKey = '';

  /// Color de la carátula, aclarado para que se lea sobre fondo oscuro.
  /// Tiñe el botón de play, la barra de progreso y las ondas.
  Color _accent = AppColors.red;
  String _accentUrl = '';

  void _ensureAccent(Song song) {
    // El color sale de la carátula que se ve (la de Deezer si ya llegó).
    final art = _art;
    final url = !song.isRadio && art.isNotEmpty ? art : song.image;
    if (url == _accentUrl) return;
    _accentUrl = url;
    final peek = CoverColor.peek(url);
    if (peek != null) _accent = _readable(peek);
    CoverColor.of(url).then((c) {
      if (!mounted || _accentUrl != url) return;
      setState(() => _accent = c == null ? AppColors.red : _readable(c));
    });
  }

  static Color _readable(Color c) {
    final h = HSLColor.fromColor(c);
    // Croma real (no la saturación HSL, que se dispara en los casi negros).
    final r = (c.r * 255), g = (c.g * 255), b = (c.b * 255);
    final chroma = ([r, g, b].reduce(math.max) - [r, g, b].reduce(math.min)) / 255;
    if (chroma < 0.10 || h.saturation < 0.18) return AppColors.red; // gris
    // En rock solo tonos cálidos (rojos, naranjas, ámbar); si no, el rojo.
    if (!MusicModeService.general && h.hue > 50 && h.hue < 330) {
      return AppColors.red;
    }
    final c2 = h
        .withSaturation(h.saturation.clamp(0.55, 0.9))
        .withLightness(h.lightness.clamp(0.52, 0.62))
        .toColor();
    // En Pulso se mezcla con el violeta de la marca para no salirse de la
    // paleta (nada de naranjas ni ámbar).
    return MusicModeService.general
        ? Color.lerp(c2, const Color(0xFF6A4CF0), 0.5)!
        : c2;
  }

  /// Carátula validada (vacía = se muestra el recorte del video).
  String _art = '';

  void _ensureInfo(Song song) {
    if (song.isRadio) {
      _infoKey = '';
      _info = null;
      _art = '';
      return;
    }
    final key = '${song.artist}|${song.title}';
    if (_infoKey == key) return;
    _infoKey = key;
    _info = null;
    // Una sola fuente de carátula, la misma del mini reproductor y las listas.
    final p0 = SongArtwork.peek(song);
    _art = SongArtwork.isReal(p0) ? p0 : '';
    SongArtwork.of(song).then((u) {
      if (mounted && _infoKey == key) {
        setState(() => _art = SongArtwork.isReal(u) ? u : '');
      }
    });
    TrackInfoService.instance.fetch(song.artist, song.title).then((i) {
      if (mounted && _infoKey == key) setState(() => _info = i);
    });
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

  void _setVideo(bool on) {
    setState(() => _showVideo = on);
    if (on) {
      _disc = false;
      _startMeasure();
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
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
    // Minimal: fondo liso.
    if (!AppLook.coverTint) return ColoredBox(color: AppColors.bg);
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
                ? AppLook.backdrop
                : Color.lerp(snap.data, AppColors.bg, 0.25)!;
            return TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: base),
              duration: const Duration(milliseconds: 600),
              builder: (context, c, _) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c ?? AppLook.backdrop, AppColors.bg],
                  ),
                ),
              ),
            );
          },
        ),
        // Una sola imagen pequeña ya desenfocada y quieta (antes «respiraba»
        // y se redibujaba en cada fotograma).
        if (url.isNotEmpty && AppLook.blurBackdrop)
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
                AppColors.bg.withValues(alpha: 0.25),
                AppColors.bg.withValues(alpha: 0.75),
                AppColors.bg,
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
    // «Atrás» con la letra abierta vuelve a la portada (no cierra todo).
    return PopScope(
      canPop: !_lyrics,
      onPopInvokedWithResult: (did, _) {
        if (!did && _lyrics) setState(() => _lyrics = false);
      },
      child: _page(context),
    );
  }

  double _up = 0;

  Widget _page(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: AppColors.bg,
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
                          key: ValueKey<String>(s?.image ?? ''),
                          child: _background(s),
                        ),
                      );
                    },
                  ),
                ),
                if (AppLook.tolex)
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
                style: TextStyle(color: AppColors.textDim, height: 1.4),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _topBar(BuildContext context) => _topBarInner(context);

  Widget _topBarInner(BuildContext context) {
    final radio = pb.song.value?.isRadio ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            iconSize: 32,
            tooltip: 'Cerrar',
            color: AppLook.coverTint ? null : AppColors.textDim,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([pb.queue, nowSource]),
              builder: (context, _) {
                final q = pb.queue.value;
                // El origen real («Tu mix», «Favoritos», «Metallica»…), en
                // su forma normal; las mayúsculas las pone el estilo.
                final src = radio
                    ? 'Radio en vivo'
                    : nowSource.value ??
                        (q.length > 1
                            ? 'Tu cola · ${thousands(q.length)} canciones'
                            : 'Una canción');
                final upper = AppLook.uppercaseTitles;
                final quiet = AppLook.minimal;
                return Column(
                  children: [
                    Text(
                      upper ? 'SONANDO DESDE' : 'Sonando desde',
                      style: TextStyle(
                        fontSize: AppType.caption,
                        letterSpacing: upper ? 1.5 : 0,
                        fontWeight: quiet ? FontWeight.w500 : FontWeight.w700,
                        color: quiet ? AppColors.textFaint : AppColors.textDim,
                      ),
                    ),
                    // Dos líneas: «TU COLA · 36 CANCIONES» ya no se corta.
                    Text(
                      upper ? src.toUpperCase() : src,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppType.bodySm,
                          fontWeight:
                              quiet ? FontWeight.w600 : FontWeight.w800),
                    ),
                    // «Guardar lo que escucho» encendido: aviso visible.
                    ValueListenableBuilder<bool>(
                      valueListenable: AutoSave.instance.on,
                      builder: (context, on, _) => !on
                          ? const SizedBox.shrink()
                          : ValueListenableBuilder<int>(
                              valueListenable: AutoSave.instance.savedCount,
                              builder: (context, n, _) => Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const _PulseDot(color: Color(0xFFE5484D), size: 6),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        n == 0
                                            ? 'Guardando lo que escuchas'
                                            : 'Guardando · $n ${n == 1 ? 'guardada' : 'guardadas'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: AppType.caption,
                                            color: AppColors.amber),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Mandar a la TV: Chromecast (radio y guardadas) o YouTube.
          ValueListenableBuilder<CastNow?>(
            valueListenable: CastService.instance.now,
            builder: (context, c, _) => IconButton(
              tooltip: c != null ? 'Sonando en ${c.device}' : 'Mandar a la TV',
              icon: Icon(
                  c != null ? Icons.cast_connected_rounded : Icons.cast_rounded,
                  color: c != null
                      ? AppColors.amber
                      : (AppLook.coverTint ? null : AppColors.textDim)),
              onPressed: () =>
                  showCastSheet(context, onYoutubeTv: _watchOnTv),
            ),
          ),
          radio ? _radioMenu() : _songMenu(),
        ],
      ),
    );
  }



  /// Menú ⋮ corto (antes 13 opciones). Locutor y «Guardar lo que escucho»
  /// viven en Ajustes; el artista se abre tocando su nombre; la TV tiene
  /// su ícono arriba.
  Widget _songMenu() {
    final view = _showVideo ? 'video' : (_disc ? 'disc' : 'cover');
    const names = {'cover': 'Portada', 'disc': 'Disco', 'video': 'Video'};
    final saved = pb.song.value != null &&
        DownloadService.instance.isSaved(pb.song.value!);
    return PopupMenuButton<String>(
      tooltip: 'Más opciones',
      icon: Icon(Icons.more_vert_rounded,
          color: AppLook.coverTint ? null : AppColors.textDim),
      color: AppColors.surfaceHigh,
      onSelected: (v) {
        switch (v) {
          case 'v_cover':
            if (_showVideo) _setVideo(false);
            setState(() => _disc = false);
            _syncAnim();
          case 'v_disc':
            if (_showVideo) _setVideo(false);
            setState(() => _disc = true);
            _syncAnim();
          case 'v_video':
            _setVideo(true);
            _syncAnim();
          case 'eq':
            Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EqScreen()));
          case 'share':
            final s = pb.song.value;
            if (s != null) ShareService.song(s);
          case 'dl':
            final s = pb.song.value;
            if (s != null) toggleDownload(context, s);
          case 'dislike':
            _dislike();
        }
      },
      itemBuilder: (_) => [
        // Vista: tres opciones normales con marca (TalkBack las lee bien).
        PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text('VISTA',
              style: AppType.overline.copyWith(color: AppColors.textDim)),
        ),
        for (final v in const ['cover', 'disc', 'video'])
          CheckedPopupMenuItem<String>(
            value: 'v_$v',
            checked: view == v,
            child: Text(names[v]!),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'eq',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.equalizer_rounded),
            title: Text('Ecualizador'),
          ),
        ),
        const PopupMenuItem(
          value: 'share',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.share_rounded),
            title: Text('Compartir'),
          ),
        ),
        PopupMenuItem(
          value: 'dl',
          child: ListTile(
            dense: true,
            leading: Icon(saved
                ? Icons.download_done_rounded
                : Icons.download_rounded),
            title: Text(saved ? 'Quitar descarga' : 'Descargar (sin internet)'),
          ),
        ),
        const PopupMenuItem(
          value: 'dislike',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.thumb_down_alt_outlined),
            title: Text('No me gusta…'),
          ),
        ),
      ],
    );
  }

  /// ¿La emisora que suena está guardada? (se consulta al abrir el menú).
  bool _stationSaved = false;

  Widget _radioMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Más opciones',
      icon: Icon(Icons.more_vert_rounded,
          color: AppLook.coverTint ? null : AppColors.textDim),
      color: AppColors.surfaceHigh,
      onOpened: () async {
        final st = await RadioService.instance.last();
        if (st == null) return;
        final v = await RadioService.instance.isSaved(st.id);
        if (mounted) setState(() => _stationSaved = v);
      },
      onSelected: (v) async {
        final m = ScaffoldMessenger.of(context);
        switch (v) {
          case 'save':
            final st = await RadioService.instance.last();
            if (st == null) return;
            if (_stationSaved) {
              await RadioService.instance.remove(st.id);
              m.showSnackBar(
                  SnackBar(content: Text('Quitada de tus emisoras: ${st.name}')));
            } else {
              await RadioService.instance.save(st);
              m.showSnackBar(
                  SnackBar(content: Text('Guardada en tus emisoras: ${st.name}')));
            }
          case 'share':
            final s = pb.song.value;
            if (s != null) unawaited(ShareService.song(s));
          case 'eq':
            Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EqScreen()));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'save',
          child: ListTile(
            dense: true,
            leading: Icon(_stationSaved
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded),
            title: Text(
                _stationSaved ? 'Quitar de mis emisoras' : 'Guardar emisora'),
          ),
        ),
        const PopupMenuItem(
          value: 'share',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.share_rounded),
            title: Text('Compartir'),
          ),
        ),
        const PopupMenuItem(
          value: 'eq',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.equalizer_rounded),
            title: Text('Ecualizador'),
          ),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, Song song) {
    _ensureInfo(song);
    _ensureAccent(song);
    if (song.isRadio) return _radioContent(context, song);
    // Con la letra abierta: solo letra, barra y controles pequeños.
    if (_lyrics) {
      return Column(
        children: [
          _topBar(context),
          Expanded(child: _pullToClose(LyricsView(song: song))),
          _status(),
          _progress(),
          _lyricsControls(),
          const SizedBox(height: 8),
        ],
      );
    }
    final info = _info;
    final rawTitle = info?.title ?? song.title;
    return Column(
      children: [
        _topBar(context),
        Expanded(child: _visual(song)),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Un renglón con desvanecido; al tocarlo se ve entero.
                      GestureDetector(
                        onTap: () => setState(() => _titleOpen = !_titleOpen),
                        child: _titleOpen
                            ? Text(
                                AppLook.title(rawTitle),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.oswald(24, height: 1.2),
                              )
                            : LayoutBuilder(builder: (context, c) {
                                final t = AppLook.title(rawTitle);
                                final st = AppType.oswald(24, height: 1.2);
                                // Solo se desvanece si de verdad no cabe.
                                final tp = TextPainter(
                                  text: TextSpan(text: t, style: st),
                                  maxLines: 1,
                                  textDirection: TextDirection.ltr,
                                  textScaler: MediaQuery.textScalerOf(context),
                                )..layout();
                                final fits = tp.width <= c.maxWidth;
                                tp.dispose();
                                final line = Text(t,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                    style: st);
                                if (fits) return line;
                                return ShaderMask(
                                  shaderCallback: (r) => const LinearGradient(
                                    colors: [
                                      Colors.white,
                                      Colors.white,
                                      Colors.transparent
                                    ],
                                    stops: [0, 0.75, 1],
                                  ).createShader(r),
                                  blendMode: BlendMode.dstIn,
                                  child: SizedBox(width: c.maxWidth, child: line),
                                );
                              }),
                      ),
                      const SizedBox(height: 2),
                      // El artista se puede tocar: abre su página.
                      InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        onTap: _openArtist,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 32),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1,
                            child: Text(
                              '${info?.artist ?? song.artist} ›',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppLook.minimal ? 15 : 16,
                                color: AppColors.textDim,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Pressable(child: FavoriteButton(song: song)),
              ]),
              if (info != null && info.meta.isNotEmpty)
                Text(
                  info.meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.label,
                    color: AppColors.textFaint,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
        _errorBanner(),
        _status(),
        _rehearsalChip(),
        _glassDock([
          _progress(),
          _controls(context, song),
          _extraControls(context, song),
        ]),
      ],
    );
  }

  /// Cristal: barra y controles sobre una lámina de vidrio (la carátula
  /// difuminada se ve a través). Los demás estilos, sin cambios.
  Widget _glassDock(List<Widget> kids) {
    final col = Column(mainAxisSize: MainAxisSize.min, children: kids);
    if (!AppLook.glass) return col;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      child: GlassPanel(
        realBlur: true,
        radius: 28,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: col,
      ),
    );
  }

  /// Ensayo activo (bucle, velocidad o tono siguen tras cerrar la hoja):
  /// se muestra para que no parezca que la canción suena rara.
  Widget _rehearsalChip() => ValueListenableBuilder<int>(
        valueListenable: RehearsalSession.instance.changed,
        builder: (context, _, __) {
          final r = RehearsalSession.instance;
          if (!r.active) return const SizedBox.shrink();
          final parts = [
            if (r.speed != 1) '${(r.speed * 100).round()} %',
            if (r.semi.round() != 0) '${r.semi.round() > 0 ? '+' : ''}${r.semi.round()} st',
            if (r.loop) 'bucle A–B',
          ];
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: InputChip(
              avatar: const Icon(Icons.piano_rounded, size: 18),
              label: Text('Ensayo: ${parts.join(' · ')}'),
              onPressed: () => showRehearsal(context, pb.song.value!),
              onDeleted: r.stopAll,
              deleteButtonTooltipMessage: 'Quitar ensayo',
            ),
          );
        },
      );

  /// «Cargando…» y similares: un renglón gris que desaparece solo.
  Widget _status() {
    return ValueListenableBuilder<String?>(
      valueListenable: pb.status,
      builder: (context, st, _) => AnimatedSize(
        duration: AppMotion.of(context, AppMotion.fast),
        child: st == null || st.isEmpty
            ? const SizedBox(width: double.infinity, height: 8)
            : Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                child: Row(children: [
                  _PulseDot(color: AppColors.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(st,
                        style: TextStyle(
                            fontSize: AppType.caption,
                            color: AppColors.textFaint)),
                  ),
                ]),
              ),
      ),
    );
  }

  /// Controles pequeños con la letra abierta.
  Widget _lyricsControls() {
    return ListenableBuilder(
      listenable: Listenable.merge([pb.playing, pb.loading, pb.index]),
      builder: (context, _) {
        final svc = PlaybackService.instance;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              iconSize: 32,
              tooltip: 'Anterior',
              onPressed: svc.hasPrevious
                  ? () {
                      HapticFeedback.lightImpact();
                      svc.previous();
                    }
                  : null,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const SizedBox(width: 12),
            IconButton.filled(
              iconSize: 32,
              // Mismo color que el play principal de cada estilo.
              style: IconButton.styleFrom(
                  backgroundColor: AppLook.minimal
                      ? AppColors.text
                      : AppColors.redBtn,
                  foregroundColor: AppLook.minimal
                      ? AppColors.bg
                      : Colors.white,
                  minimumSize: const Size(56, 56)),
              tooltip: pb.playing.value ? 'Pausar' : 'Reproducir',
              onPressed: () {
                HapticFeedback.mediumImpact();
                pb.playing.value ? svc.pause() : svc.play();
              },
              icon: Icon(pb.playing.value
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
            ),
            const SizedBox(width: 12),
            IconButton(
              iconSize: 32,
              tooltip: 'Siguiente',
              onPressed: svc.hasNext
                  ? () {
                      HapticFeedback.lightImpact();
                      svc.next();
                    }
                  : null,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: TextButton.icon(
                style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    foregroundColor: AppColors.amber),
                onPressed: () => setState(() => _lyrics = false),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Ocultar letra',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        );
      },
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

  /// Acciones de abajo: guardar, letra, cola y dormir.
  Widget _extraControls(BuildContext context, Song song) {
    Widget btn(IconData icon, String label, VoidCallback onTap,
        {bool on = false}) {
      final c = on
          ? (AppLook.minimal ? AppColors.text : AppColors.amber)
          : (AppLook.minimal ? AppColors.textFaint : AppColors.textDim);
      // Flexible: con letra grande o «Dormir 25 min» la etiqueta se encoge
      // en vez de cortarse («A una li…»).
      return Expanded(
        child: Semantics(
          button: true,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                child: ExcludeSemantics(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: AppLook.minimal ? 22 : 24, color: c),
                    const SizedBox(height: 4),
                    // Nunca se parte una palabra («Añadi-r»): cada renglón
                    // (máx. 2, cortando entre palabras) se encoge si no cabe.
                    for (final line in _labelLines(label))
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(line,
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: AppType.caption,
                                fontWeight: FontWeight.w600,
                                height: 1.1,
                                color: c)),
                      ),
                  ],
                )),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: ListenableBuilder(
        listenable: Listenable.merge([pb.sleepLabel, DjVoice.instance.on]),
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            if (!song.isRadio) ...[
              btn(Icons.playlist_add_rounded, 'Añadir',
                  () => showAddToPlaylist(context, song)),
              btn(_lyrics ? Icons.lyrics_rounded : Icons.lyrics_outlined,
                  'Letra', () => setState(() => _lyrics = !_lyrics),
                  on: _lyrics),
              btn(Icons.queue_music_rounded, 'Cola', () => _showQueue(context)),
              // Modo ensayo: tonalidad, acordes, metrónomo y bucle A–B.
              btn(Icons.piano_rounded, 'Tocar', () => showRehearsal(context, song)),
            ],
            // El locutor se enciende aquí mismo (antes solo en Ajustes).
            btn(
                DjVoice.instance.on.value
                    ? Icons.record_voice_over_rounded
                    : Icons.voice_over_off_rounded,
                'Voz',
                () => DjVoice.instance.set(!DjVoice.instance.on.value),
                on: DjVoice.instance.on.value),
            btn(Icons.bedtime_outlined,
                pb.sleepLabel.value == null ? 'Dormir' : pb.sleepLabel.value!,
                _sleepSheet,
                on: pb.sleepLabel.value != null),
          ],
        ),
      ),
    );
  }

  Widget _noCover(Song song) {
    return Container(
      padding: const EdgeInsets.all(22),
      alignment: Alignment.bottomLeft,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.redDeep, AppColors.surfaceWarm, AppColors.surface],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SIN PORTADA',
              style: TextStyle(
                  fontSize: AppType.caption,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                  color: AppColors.amber)),
          const SizedBox(height: 6),
          Text(song.artist.toUpperCase(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppType.display, fontFamily: AppType.head, fontVariations: [FontVariation('wght', 700)], fontWeight: FontWeight.w700, height: 1.0)),
        ],
      ),
    );
  }

  Widget _cover(Song song) {
    return LayoutBuilder(builder: (context, box) {
      final art = _art;
      // Siempre cuadrada: sin portada real, se recorta el centro del video
      // (sin las bandas negras de las miniaturas de YouTube).
      final square = art.isNotEmpty;
      // Sin las barras falsas, la portada usa todo el ancho útil (≈334 dp).
      final w = math.max(160.0, math.min(box.maxWidth - 56, box.maxHeight - 12));
      final fallback = song.image;
      final thumb = square
          ? art
          : (fallback.isNotEmpty || song.videoId.isEmpty
              ? fallback
              : 'https://i.ytimg.com/vi/${song.videoId}/hqdefault.jpg');
      if (_showVideo) {
        // 16:9 exacto y a todo el ancho: antes el alto mínimo de 200 dp
        // dejaba franjas negras arriba y abajo.
        final vw = math.max(
            200.0, math.min(box.maxWidth - 16, (box.maxHeight - 12) * 16 / 9));
        final vh = vw * 9 / 16;
        return Center(
          child: SizedBox(
            key: _slotKey,
            width: vw,
            height: vh,
            child: const ColoredBox(color: Colors.black),
          ),
        );
      }
      final radius = AppLook.r(AppLook.minimal ? 16 : AppRadius.md);
      return _swipeable(
        Center(
          child: AnimatedScale(
            // Quieta mientras suena; al pausar baja un poco (como Apple Music).
            scale: pb.playing.value || _reduced ? 1.0 : 0.94,
            duration: AppMotion.of(context, AppMotion.base),
            curve: Curves.easeOutCubic,
            child: Hero(
              tag: kNowPlayingHero,
              child: Container(
                width: w,
                height: w,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: AppLook.minimal
                      ? Border.all(color: AppColors.outline)
                      : null,
                  boxShadow: AppLook.minimal
                      ? null
                      : const [
                          BoxShadow(
                              color: Color.fromRGBO(0, 0, 0, 0.45),
                              blurRadius: 24,
                              offset: Offset(0, 12)),
                        ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: Transform.scale(
                    scale: square ? 1.0 : 1.34,
                    child: thumb.isEmpty
                        ? _noCover(song)
                        : SavedImage(
                            thumb,
                            error: fallback.isEmpty || fallback == thumb
                                ? _noCover(song)
                                : SavedImage(fallback, error: _noCover(song)),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  /// Deslizar la portada (o el disco) a los lados cambia de canción.
  /// true mientras la portada se anima sola (salir, entrar o volver).
  bool _swipeAnim = false;

  /// Confirma el deslizamiento: la portada sale por un lado, cambia la
  /// canción y la nueva entra por el otro (antes rebotaba al centro).
  Future<void> _commitSwipe(bool toNext) async {
    final svc = PlaybackService.instance;
    final radio = pb.song.value?.isRadio ?? false;
    // Sin a dónde ir: vuelve al centro y dice por qué (antes no pasaba nada).
    if (!radio && (toNext ? !svc.hasNext : !svc.hasPrevious)) {
      await swipeStep(context, toNext ? 1 : -1);
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      setState(() {
        _swipeAnim = true;
        _swipe = 0;
      });
      return;
    }
    final w = MediaQuery.sizeOf(context).width;
    setState(() {
      _swipeAnim = true;
      _swipe = toNext ? -w : w;
    });
    await Future<void>.delayed(const Duration(milliseconds: 170));
    if (!mounted) return;
    // Canción siguiente/anterior, o emisora guardada siguiente/anterior.
    final ok = await swipeStep(context, toNext ? 1 : -1);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _swipeAnim = true;
        _swipe = 0;
      });
      return;
    }
    setState(() {
      _swipeAnim = false;
      _swipe = toNext ? w * 0.6 : -w * 0.6;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() {
      _swipeAnim = true;
      _swipe = 0;
    });
  }

  /// Deslizar la portada (o el disco) a los lados cambia de canción.
  Widget _swipeable(Widget child) {
    // TalkBack: deslizar la carátula también como acciones.
    return Semantics(
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Siguiente canción'):
            PlaybackService.instance.next,
        const CustomSemanticsAction(label: 'Canción anterior'):
            PlaybackService.instance.previous,
      },
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _swipeAnim = false,
      onHorizontalDragUpdate: (d) => setState(() => _swipe += d.delta.dx),
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (_swipe < -70 || v < -400) {
          _commitSwipe(true);
        } else if (_swipe > 70 || v > 400) {
          _commitSwipe(false);
        } else {
          setState(() {
            _swipeAnim = true;
            _swipe = 0;
          });
        }
      },
      onHorizontalDragCancel: () => setState(() {
        _swipeAnim = true;
        _swipe = 0;
      }),
      child: AnimatedContainer(
        duration: _swipeAnim
            ? AppMotion.of(context, const Duration(milliseconds: 170))
            : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(_swipe, 0, 0),
        child: Opacity(
          opacity: (1 - _swipe.abs() / 500).clamp(0.3, 1.0),
          child: child,
        ),
      ),
    ));
  }

  Widget _visual(Song song) {
    if (!_disc || _showVideo) return _cover(song);
    return LayoutBuilder(builder: (context, box) {
      // Amplificador: debajo va el vúmetro (su «firma»).
      final vu = AppLook.amp ? 64.0 : 0.0;
      final disc = math.max(
          120.0, math.min(box.maxWidth - 64, box.maxHeight - 16 - vu));
      return _swipeable(Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              RotationTransition(
                turns: _spin,
                child: SizedBox(
                  width: disc,
                  height: disc,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          // Negro del estilo (no azulado sobre el marrón).
                          color: Color.lerp(Colors.black, AppColors.bg, 0.6),
                          boxShadow: AppLook.glow
                              ? [
                                  BoxShadow(
                                    color: AppColors.red.withValues(alpha: 0.35),
                                    blurRadius: 40,
                                  ),
                                ]
                              : const [
                                  BoxShadow(
                                      color: Color.fromRGBO(0, 0, 0, 0.5),
                                      blurRadius: 24),
                                ],
                        ),
                      ),
                      CustomPaint(
                        size: Size.square(disc),
                        painter: _GroovesPainter(),
                      ),
                      CoverArt(
                        url: _art.isNotEmpty ? _art : song.image,
                        size: disc * 0.46,
                        radius: disc * 0.23,
                        shadow: false,
                      ),
                      Container(
                        width: disc * 0.05,
                        height: disc * 0.05,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.bg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Brazo dorado (solo Amplificador); no gira con el disco.
              if (AppLook.amp)
                IgnorePointer(
                  child: CustomPaint(
                    size: Size.square(disc),
                    painter: TonearmPainter(AppColors.amber),
                  ),
                ),
            ],
          ),
          if (AppLook.amp) ...[
            const SizedBox(height: 12),
            VuMeter(on: pb.playing.value),
          ],
        ],
      ));
    });
  }

  void _showSkipped() => showSkippedDialog(context);

  Widget _progress() {
    return ListenableBuilder(
      listenable: Listenable.merge([pb.position, pb.duration]),
      builder: (context, _) {
        final total = (pb.duration.value ?? Duration.zero).inMilliseconds;
        final totalD = total > 0 ? total.toDouble() : 1.0;
        final posMs = pb.position.value.inMilliseconds.toDouble();
        final value = (_drag ?? posMs).clamp(0.0, totalD).toDouble();
        final shown = Duration(milliseconds: value.round());
        final remaining =
            Duration(milliseconds: total > 0 ? total - value.round() : 0);
        final minimal = AppLook.minimal;
        final dragging = _drag != null;
        // Firma de cada estilo en la barra: púa (Clásico), punto solo al
        // tocar y pista fina (Minimal), punto normal (Amplificador).
        final theme = SliderTheme.of(context).copyWith(
          trackHeight: minimal ? 2 : 4,
          activeTrackColor: minimal ? AppColors.text : _accent,
          inactiveTrackColor: minimal
              ? AppColors.outline
              : const Color.fromRGBO(255, 255, 255, 0.18),
          thumbColor: Colors.white,
          thumbShape: minimal
              ? RoundSliderThumbShape(enabledThumbRadius: dragging ? 5 : 0)
              : AppLook.classic
                  ? const _PickThumb()
                  : const RoundSliderThumbShape(enabledThumbRadius: 6),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              LayoutBuilder(builder: (context, box) {
                final frac = total > 0 ? value / totalD : 0.0;
                final x = 24 + (box.maxWidth - 48) * frac;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SliderTheme(
                      data: theme,
                      child: Slider(
                        value: total > 0 ? value : 0.0,
                        min: 0.0,
                        max: totalD,
                        // TalkBack dice «1:42 de 3:58», no un porcentaje.
                        semanticFormatterCallback: (v) =>
                            '${_fmt(Duration(milliseconds: v.round()))} de '
                            '${_fmt(Duration(milliseconds: totalD.round()))}',
                        onChanged: total > 0
                            ? (v) {
                                // Un «clic» cada 10 s al arrastrar.
                                final t = v ~/ 10000;
                                if (t != _dragTick) {
                                  _dragTick = t;
                                  HapticFeedback.selectionClick();
                                }
                                setState(() => _drag = v);
                              }
                            : null,
                        onChangeEnd: (v) {
                          PlaybackService.instance
                              .seek(Duration(milliseconds: v.round()));
                          _dragTick = -1;
                          setState(() => _drag = null);
                        },
                      ),
                    ),
                    // Globo con el tiempo mientras arrastras.
                    if (dragging)
                      Positioned(
                        left: (x - 30).clamp(0.0, box.maxWidth - 60),
                        top: -30,
                        child: IgnorePointer(
                          child: Container(
                            width: 60,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceHigh,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Text(_fmt(shown),
                                style: AppType.oswald(14)),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_fmt(shown), style: _timeStyle),
                    // Antes de que cargue: la duración conocida de la
                    // canción (Deezer o la lista), no «--:--».
                    Text(
                        total > 0
                            ? '-${_fmt(remaining)}'
                            : ((pb.song.value?.durationMs ?? 0) > 0
                                ? _fmt(Duration(
                                    milliseconds: pb.song.value!.durationMs))
                                : '--:--'),
                        style: _timeStyle),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static TextStyle get _timeStyle => TextStyle(
    fontSize: AppType.caption,
    color: AppColors.textDim,
    fontWeight: FontWeight.w500,
    fontFeatures: [ui.FontFeature.tabularFigures()],
  );

  Widget _controls(BuildContext context, Song song) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListenableBuilder(
        listenable: Listenable.merge([pb.playing, pb.loading, pb.index, pb.queue]),
        builder: (context, _) {
          final svc = PlaybackService.instance;
          final loading = pb.loading.value;
          final playing = pb.playing.value;
          final minimal = AppLook.minimal;
          final side = minimal ? AppColors.textFaint : AppColors.textDim;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                iconSize: minimal ? 24 : 26,
                tooltip: 'Aleatorio',
                color: side,
                icon: const Icon(Icons.shuffle_rounded),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  svc.queueShuffle();
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                        content: const Text('Mezclé lo que sigue'),
                        duration: const Duration(seconds: 4),
                        action: SnackBarAction(
                            label: 'Deshacer', onPressed: svc.queueUnshuffle)));
                },
              ),
              IconButton(
                iconSize: minimal ? 40 : 44,
                color: Colors.white,
                disabledColor: AppColors.textFaint,
                tooltip: 'Anterior',
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: svc.hasPrevious
                    ? () {
                        HapticFeedback.lightImpact();
                        svc.previous();
                      }
                    : null,
              ),
              Pressable(child: _playButton(svc, loading, playing)),
              IconButton(
                iconSize: minimal ? 40 : 44,
                color: Colors.white,
                disabledColor: AppColors.textFaint,
                tooltip: 'Siguiente',
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: svc.hasNext
                    ? () {
                        HapticFeedback.lightImpact();
                        svc.next();
                      }
                    : null,
              ),
              ValueListenableBuilder<int>(
                valueListenable: pb.repeat,
                builder: (context, rep, _) {
                  final on = rep != 0;
                  // Minimal: activo = blanco con un punto (no por color).
                  final c = on
                      ? (minimal ? AppColors.text : AppColors.amber)
                      : side;
                  return IconButton(
                    iconSize: minimal ? 24 : 26,
                    tooltip: rep == 0
                        ? 'Repetir: no'
                        : rep == 1
                            ? 'Repetir lista'
                            : 'Repetir una',
                    color: c,
                    icon: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(rep == 2
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded),
                      if (minimal && on)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: AppColors.text),
                        ),
                    ]),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      svc.setRepeat((rep + 1) % 3);
                    },
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _playButton(PlaybackService svc, bool loading, bool playing) {
    final minimal = AppLook.minimal;
    // El color de la carátula va solo aquí, oscurecido para que el ícono
    // blanco se lea (≥3:1).
    final hsl = HSLColor.fromColor(_accent);
    final base = hsl.withLightness(math.min(hsl.lightness, 0.45)).toColor();
    final dark = hsl.withLightness(0.30).toColor();
    final size = minimal ? 72.0 : 76.0;
    final iconColor = minimal ? AppColors.bg : Colors.white;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.slow),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: minimal ? AppColors.text : null,
        gradient: minimal
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: AppLook.glow ? [base, dark] : [base, base],
              ),
        boxShadow: AppLook.glow
            ? [
                BoxShadow(
                  color: base.withValues(alpha: 0.45),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: Semantics(
          button: true,
          label: playing ? 'Pausar' : 'Reproducir',
          child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.mediumImpact();
            playing ? svc.pause() : svc.play();
          },
          child: Center(
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.fast),
              transitionBuilder: (c, a) => ScaleTransition(
                  scale: a,
                  child: RotationTransition(
                      turns: Tween<double>(begin: -0.12, end: 0).animate(a),
                      child: c)),
              child: loading
                  ? SizedBox(
                      key: const ValueKey<String>('load'),
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: minimal ? 2 : 3,
                        color: iconColor,
                      ),
                    )
                  : Icon(
                      playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      key: ValueKey<bool>(playing),
                      size: minimal ? 36 : 44,
                      color: iconColor,
                    ),
            ),
          ),
        ),
        ),
      ),
    );
  }

}
