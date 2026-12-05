import '../widgets/recognize_sheet.dart';
import '../services/auto_save.dart';
import '../widgets/download_action.dart';
import '../services/download_service.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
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
import '../services/playback_service.dart';
import '../services/music_mode.dart';
import '../widgets/rock_decor.dart';
import '../theme/app_theme.dart';
import '../widgets/favorite_button.dart';
import '../widgets/music_card.dart';
import '../widgets/lyrics_view.dart';
import '../widgets/mini_player.dart';
import '../widgets/pressable.dart';
import '../widgets/sleep_wake_sheet.dart';
import 'artist_screen.dart';
import 'eq_screen.dart';
import 'radio_screen.dart';
import '../widgets/playback_ui.dart';
import '../widgets/player_route.dart';
import '../widgets/swipe_change.dart';
import '../services/radio_service.dart';
import '../services/dj_voice.dart';
import '../services/radio_now.dart';
import '../widgets/nav_signals.dart';
import 'search_hub.dart';
import 'search_screen.dart';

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
  late final Ticker _ticker;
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
    _ticker = createTicker((_) => _measure());
    _spin = AnimationController(
        vsync: this, duration: const Duration(seconds: 14));
    pb.playing.addListener(_onPlaying);
    _syncAnim();
    if (_showVideo) _startMeasure();
  }

  void _startMeasure() {
    if (!_ticker.isActive) _ticker.start();
    _measureTimer ??= Timer.periodic(
        const Duration(milliseconds: 150), (_) { if (mounted) _measure(); });
  }

  void _stopMeasure() {
    if (_ticker.isActive) _ticker.stop();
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

  Future<void> _confirmBlock() async {
    final s = pb.song.value;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('¿Bloquear este artista?'),
        content: Text(
            'No volverá a salir «${s.artist}» en búsquedas ni mixes. Lo desbloqueas en Ajustes → Filtros.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Bloquear',
                  style: TextStyle(color: AppColors.redText))),
        ],
      ),
    );
    if (ok == true) await _block();
  }

  Future<void> _toggleAutoSave() async {
    final m = ScaffoldMessenger.of(context);
    void say(String t) => m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, content: Text(t)));
    if (AutoSave.instance.on.value) {
      final n = AutoSave.instance.savedCount.value;
      await AutoSave.instance.disable();
      say(n == 0
          ? 'Ya no se guarda lo que escuchas.'
          : 'Listo: se guardaron $n. Están en Mi música → Listas → Descargadas.');
      return;
    }
    final err = await AutoSave.instance.enable();
    if (err != null) {
      say(err);
      return;
    }
    say('Cada canción que suene completa se guardará sola. La que ya va a la mitad no.');
  }

  /// Chromecast / TV: abre el mismo video en la app de YouTube, en el
  /// mismo segundo, y pausa aquí. Allí se toca el botón de transmitir.
  Future<void> _watchOnTv() async {
    final s = pb.song.value;
    if (s == null) return;
    final t = pb.position.value.inSeconds;
    final url = s.videoId.isNotEmpty
        ? 'https://www.youtube.com/watch?v=${s.videoId}&t=${t}s'
        : 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${s.artist} ${s.title}')}';
    await PlaybackService.instance.pause();
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(ok
            ? 'Se abrió en YouTube: toca el ícono de transmitir para verla en la TV.'
            : 'No pude abrir YouTube en este teléfono.'),
      ));
  }

  /// Solo esta canción (el artista sigue sonando). Pasa a la siguiente.
  Future<void> _blockSong() async {
    final s = pb.song.value;
    if (s == null) return;
    await BlockService.instance.addSong(s);
    final label = BlockService.songLabel(s);
    pb.bumpLibrary();
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        content: Text('No volverá a sonar «${s.title}».'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            await BlockService.instance.removeSong(label);
            pb.bumpLibrary();
          },
        ),
      ));
    PlaybackService.instance.next();
  }

  Future<void> _block() async {
    final s = pb.song.value;
    if (s == null) return;
    final name = s.artist
        .replaceAll(
            RegExp(r'\s*(-\s*topic|vevo|oficial|official)\s*$',
                caseSensitive: false),
            '')
        .trim();
    if (name.isEmpty) return;
    await BlockService.instance.add(name);
    pb.bumpLibrary();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, 
        content: Text('Listo: no volverá a salir «$name».'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            await BlockService.instance.remove(name);
            pb.bumpLibrary();
          },
        ),
      ));
    if (PlaybackService.instance.hasNext) PlaybackService.instance.next();
  }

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
    _ticker.dispose();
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
              child: Image.network(
                url,
                cacheWidth: 64,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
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

  Widget _page(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: GestureDetector(
        // Arrastrar hacia abajo en cualquier zona libre: la pantalla sigue
        // al dedo y se cierra al pasar 120 dp o con un gesto rápido.
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (d) =>
            setState(() => _pull = math.max(0, _pull + d.delta.dy)),
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (_pull > 120 || v > 700) {
            Navigator.of(context).maybePop();
          } else {
            setState(() => _pull = 0);
          }
        },
        onVerticalDragCancel: () => setState(() => _pull = 0),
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
                        duration: const Duration(milliseconds: 500),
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
                            ? 'Tu cola · ${q.length} canciones'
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
                    Text(
                      upper ? src.toUpperCase() : src,
                      maxLines: 1,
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
          radio ? _radioMenu() : _songMenu(),
        ],
      ),
    );
  }


  /// Fila de «Vista» del menú: portada, disco o video.
  PopupMenuItem<String> _viewItem(String value, String label, bool on) =>
      PopupMenuItem<String>(
        value: value,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 12),
          leading: Icon(
              on ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: on ? AppColors.redText : AppColors.textDim,
              size: 20),
          title: Text(label),
        ),
      );

  Widget _songMenu() {
    final view = _showVideo ? 'video' : (_disc ? 'disc' : 'cover');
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
          case 'dj':
            DjVoice.instance.set(!DjVoice.instance.on.value);
          case 'artist':
            _openArtist();
          case 'share':
            final s = pb.song.value;
            if (s != null) ShareService.song(s);
          case 'tv':
            _watchOnTv();
          case 'autosave':
            _toggleAutoSave();
          case 'dl':
            final s = pb.song.value;
            if (s != null) toggleDownload(context, s);
          case 'nosong':
            _blockSong();
          case 'block':
            _confirmBlock();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text('VISTA',
              style: AppType.overline.copyWith(color: AppColors.textDim)),
        ),
        _viewItem('v_cover', 'Portada', view == 'cover'),
        _viewItem('v_disc', 'Disco', view == 'disc'),
        _viewItem('v_video', 'Video', view == 'video'),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'eq',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.equalizer_rounded),
            title: Text('Ecualizador'),
          ),
        ),
        PopupMenuItem(
          value: 'dj',
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.record_voice_over_outlined),
            title: const Text('Locutor IA'),
            trailing: Icon(
                DjVoice.instance.on.value
                    ? Icons.toggle_on_rounded
                    : Icons.toggle_off_outlined,
                size: 32,
                color: DjVoice.instance.on.value
                    ? AppColors.redText
                    : AppColors.textDim),
          ),
        ),
        const PopupMenuItem(
          value: 'artist',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.person_outline_rounded),
            title: Text('Ver artista y discos'),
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
          value: 'autosave',
          child: ListTile(
            dense: true,
            leading: Icon(AutoSave.instance.on.value
                ? Icons.stop_circle_outlined
                : Icons.fiber_manual_record_outlined),
            title: Text(AutoSave.instance.on.value
                ? 'Dejar de guardar lo que escucho'
                : 'Guardar lo que escucho'),
          ),
        ),
        PopupMenuItem(
          value: 'dl',
          child: ListTile(
            dense: true,
            leading: Icon(pb.song.value != null &&
                    DownloadService.instance.isSaved(pb.song.value!)
                ? Icons.download_done_rounded
                : Icons.download_rounded),
            title: Text(pb.song.value != null &&
                    DownloadService.instance.isSaved(pb.song.value!)
                ? 'Quitar descarga'
                : 'Descargar (sin internet)'),
          ),
        ),
        const PopupMenuItem(
          value: 'tv',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.cast_rounded),
            title: Text('Ver en la TV'),
          ),
        ),
        const PopupMenuItem(
          value: 'nosong',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.thumb_down_alt_outlined),
            title: Text('No volver a poner esta canción'),
          ),
        ),
        PopupMenuItem(
          value: 'block',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.block_rounded, color: AppColors.redText),
            title: Text('Bloquear artista',
                style: TextStyle(color: AppColors.redText)),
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
            if (s != null) ShareService.song(s);
          case 'eq':
            Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EqScreen()));
          case 'dj':
            DjVoice.instance.set(!DjVoice.instance.on.value);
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
        PopupMenuItem(
          value: 'dj',
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.record_voice_over_outlined),
            title: const Text('Locutor IA'),
            trailing: Icon(
                DjVoice.instance.on.value
                    ? Icons.toggle_on_rounded
                    : Icons.toggle_off_outlined,
                size: 32,
                color: DjVoice.instance.on.value
                    ? AppColors.redText
                    : AppColors.textDim),
          ),
        ),
      ],
    );
  }

  void _openArtist() {
    final s = pb.song.value;
    if (s == null || s.isRadio) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ArtistScreen(name: _info?.artist ?? s.artist)));
  }

  Future<void> _showHeard(String station) async {
    final l = await RadioNow.history(station);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: l.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                    'Esta emisora todavía no ha dicho qué canciones suenan (no todas lo envían).',
                    style: TextStyle(color: AppColors.textDim)),
              )
            : ListView(shrinkWrap: true, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text('Sonó en $station',
                      style: const TextStyle(
                          fontSize: AppType.title, fontWeight: FontWeight.w800)),
                ),
                for (final e in l)
                  ListTile(
                    title: Text(e.$1, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${e.$2.hour.toString().padLeft(2, '0')}:${e.$2.minute.toString().padLeft(2, '0')}',
                        style: TextStyle(color: AppColors.textDim)),
                    trailing: IconButton(
                      tooltip: 'Guardar en favoritas',
                      icon: const Icon(Icons.favorite_border_rounded),
                      onPressed: () async {
                        final m = ScaffoldMessenger.of(context);
                        final sv = await RadioNow.save(e.$1);
                        m.showSnackBar(SnackBar(
                            content: Text(sv == null
                                ? 'No la encontré para guardarla.'
                                : 'Guardada: ${sv.title}')));
                      },
                    ),
                  ),
              ]),
      ),
    );
  }

  Widget _liveBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 4),
      child: Column(
        children: [
          // «¿Qué está sonando?»: lo que envía la emisora.
          ValueListenableBuilder<(String, String)?>(
            valueListenable: RadioNow.song,
            builder: (context, p, _) {
              final station = pb.song.value?.title ?? '';
              final now = p == null ? '' : '${p.$1} - ${p.$2}';
              return Column(children: [
                if (p != null) ...[
                  Text('AHORA SUENA',
                      style: AppType.overline.copyWith(color: AppColors.amber)),
                  const SizedBox(height: 4),
                  Text('${p.$1} — ${p.$2}',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                      icon: const Icon(Icons.favorite_border_rounded, size: 18),
                      label: const Text('Favorita'),
                      onPressed: () async {
                        final m = ScaffoldMessenger.of(context);
                        final sv = await RadioNow.save(now);
                        m.showSnackBar(SnackBar(
                            content: Text(sv == null
                                ? 'No la encontré para guardarla.'
                                : 'Guardada en favoritas: ${sv.title}')));
                      },
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                      icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                      label: const Text('Escuchar completa'),
                      onPressed: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        mainTabWant.value = 1;
                        searchHubWantMode.value = 0;
                        searchWantQuery.value = '${p.$1} ${p.$2}';
                      },
                    ),
                  ]),
                ] else ...[
                  Text('Esta emisora no dice qué canción suena.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: AppType.label, color: AppColors.textFaint)),
                  const SizedBox(height: 8),
                  // Reconoce la canción escuchando la señal (clave AudD).
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    icon: const Icon(Icons.hearing_rounded, size: 20),
                    label: const Text('¿Qué canción es?'),
                    onPressed: () => showRecognizeSheet(context,
                        streamUrl: pb.song.value?.url ?? ''),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(alignment: WrapAlignment.center, children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text('Lo que sonó'),
                    onPressed: () => _showHeard(station),
                  ),
                  ValueListenableBuilder<List<Song>?>(
                    valueListenable: SongQueueMemory.queue,
                    builder: (context, q, _) => q == null || q.isEmpty
                        ? const SizedBox.shrink()
                        : TextButton.icon(
                            style: TextButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                foregroundColor: AppColors.amber),
                            onPressed: SongQueueMemory.resume,
                            icon: const Icon(Icons.undo_rounded, size: 18),
                            label: Text('Volver a tu cola · ${q.length}'),
                          ),
                  ),
                ]),
              ]);
            },
          ),
        ],
      ),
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
                                    stops: [0, 0.88, 1],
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
        _progress(),
        _controls(context, song),
        _extraControls(context, song),
        const SizedBox(height: 8),
      ],
    );
  }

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

  // ------------------------------------------------------------- radio
  Widget _radioContent(BuildContext context, Song song) {
    return Column(
      children: [
        _topBar(context),
        Expanded(
          child: _pullToClose(SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 12),
                // Deslizar la placa cambia a otra emisora guardada.
                _swipeable(_stationPlate(song)),
                _errorBanner(),
                _liveBar(),
              ],
            ),
          )),
        ),
        _radioControls(),
        const SizedBox(height: 12),
      ],
    );
  }

  /// Placa de la emisora: logo nítido (no ampliado) y «● EN VIVO».
  Widget _stationPlate(Song song) {
    final st = RadioStation(
        id: song.query, name: song.title, url: '', favicon: song.image);
    // Con letra grande la placa se achica para que todo quepa.
    final big = MediaQuery.textScalerOf(context).scale(10) > 12;
    return Container(
      width: big ? 240 : 300,
      padding: EdgeInsets.symmetric(vertical: big ? 18 : 28, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.xl)),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        children: [
          StationLogo(station: st, size: 120, radius: AppLook.r(AppRadius.lg)),
          const SizedBox(height: 16),
          Text(
            AppLook.title(song.title),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.oswald(26, height: 1.1),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.redBtn,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _PulseDot(color: Colors.white, size: 7),
              const SizedBox(width: 6),
              const Text('EN VIVO',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: AppType.caption,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5)),
            ]),
          ),
        ],
      ),
    );
  }

  /// Radio: solo lo que funciona (otra emisora · parar/sonar · dormir).
  Widget _radioControls() {
    return ListenableBuilder(
      listenable: Listenable.merge([pb.playing, pb.loading, pb.sleepLabel]),
      builder: (context, _) {
        final svc = PlaybackService.instance;
        final loading = pb.loading.value;
        final playing = pb.playing.value;
        Widget side(IconData i, String label, VoidCallback onTap,
                {bool on = false}) =>
            SizedBox(
              width: 96,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i,
                        size: 26,
                        color: on ? AppColors.amber : AppColors.textDim),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: AppType.caption,
                              color: on ? AppColors.amber : AppColors.textDim)),
                    ),
                  ]),
                ),
              ),
            );
        return Column(children: [
          if (loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Conectando con la emisora…',
                  style: TextStyle(
                      fontSize: AppType.caption, color: AppColors.textFaint)),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              side(Icons.radio_rounded, 'Otra emisora', () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                mainTabWant.value = 1;
                searchHubWantMode.value = 2;
              }),
              Semantics(
                button: true,
                label: playing ? 'Detener' : 'Escuchar',
                child: SizedBox(
                  width: 76,
                  height: 76,
                  child: Stack(alignment: Alignment.center, children: [
                    if (loading)
                      const SizedBox(
                        width: 76,
                        height: 76,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    Material(
                      color: AppColors.redBtn,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          playing ? svc.pause() : svc.play();
                        },
                        child: SizedBox(
                          width: loading ? 66 : 76,
                          height: loading ? 66 : 76,
                          child: Icon(
                              playing
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                              size: 40,
                              color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              side(
                  Icons.bedtime_outlined,
                  pb.sleepLabel.value ?? 'Dormir',
                  _sleepSheet,
                  on: pb.sleepLabel.value != null),
            ],
          ),
        ]);
      },
    );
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
                    // Misma letra para todos: si no cabe, pasa a 2 renglones
                    // en vez de encogerse.
                    Text(label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: AppType.caption,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                            color: c)),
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
        listenable: pb.sleepLabel,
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
            ],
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
        final vh = math.max(200.0, w * 9 / 16);
        return Center(
          child: SizedBox(
            key: _slotKey,
            width: math.max(w, 200),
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
                        : Image.network(
                            thumb,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => fallback.isEmpty
                                ? _noCover(song)
                                : Image.network(fallback, fit: BoxFit.cover),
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
      HapticFeedback.heavyImpact();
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
    return GestureDetector(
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
    );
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

  Widget _errorBanner() {
    return ValueListenableBuilder<String?>(
      valueListenable: pb.error,
      builder: (context, err, _) {
        if (err == null || err.isEmpty) return const SizedBox.shrink();
        if (err.startsWith('Se detuvo: varias')) return _stoppedCard();
        final song = pb.song.value;
        // Cada aviso con el botón que le corresponde, y ninguno más.
        final skipped = err.startsWith('Omitimos');
        // El video de la canción que FALLÓ (no la que suena ahora).
        final failedId = pb.errorVideo.value;
        final blocked = err.contains('no se puede reproducir aquí') &&
            failedId != null &&
            song != null &&
            !song.isRadio;
        final quiet = AppLook.minimal;
        final fg = quiet ? AppColors.text : AppColors.amber;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: BoxDecoration(
              color: quiet ? AppColors.surface : AppColors.amberTint,
              borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
              border: Border.all(
                  color: quiet ? AppColors.outline : AppColors.amberLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        color: AppColors.amber, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        err,
                        style: TextStyle(
                          color: fg,
                          fontSize: AppType.label,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                if (skipped || blocked)
                  Wrap(spacing: 8, children: [
                    if (skipped)
                      TextButton(
                          onPressed: _showSkipped,
                          child: const Text('Ver cuáles')),
                    if (blocked)
                      TextButton(
                        onPressed: () => launchUrl(
                            Uri.parse(
                                'https://www.youtube.com/watch?v=$failedId'),
                            mode: LaunchMode.externalApplication),
                        child: const Text('Abrir en YouTube'),
                      ),
                  ]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _stoppedCard() {
    final last = SkipLog.entries.take(4).toList();
    String name(String e) {
      final a = e.indexOf('«');
      final b = e.indexOf('»');
      return (a >= 0 && b > a) ? e.substring(a + 1, b) : e;
    }

    final song = pb.song.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.amberTint,
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
          border:
              Border.all(color: AppColors.amberLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text('LA MÚSICA SE DETUVO',
                    style: TextStyle(
                        color: AppColors.amber,
                        fontSize: AppType.caption,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w800)),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: 'Cerrar aviso',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => pb.error.value = null,
                ),
              ),
            ]),
            const SizedBox(height: 6),
            const Text(
                'Las últimas canciones no se pueden reproducir en apps porque '
                'YouTube las bloquea. No es un problema de tu teléfono ni de '
                'tu internet.',
                style: TextStyle(fontSize: AppType.label, height: 1.35)),
            const SizedBox(height: 8),
            for (final e in last)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(children: [
                  Expanded(
                    child: Text(name(e),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: AppType.bodySm, fontWeight: FontWeight.w700)),
                  ),
                  Text('Bloqueada',
                      style: TextStyle(
                          color: AppColors.amber,
                          fontSize: AppType.caption,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              FilledButton(
                style:
                    FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () {
                  pb.error.value = null;
                  Navigator.of(context).maybePop();
                },
                child: const Text('Seguir con otro artista'),
              ),
              TextButton(
                  onPressed: _showSkipped, child: const Text('Ver cuáles')),
              if (song != null &&
                  (pb.errorVideo.value ?? song.videoId).isNotEmpty &&
                  !song.isRadio)
                TextButton(
                  onPressed: () => launchUrl(
                      Uri.parse(
                          'https://www.youtube.com/watch?v=${pb.errorVideo.value ?? song.videoId}'),
                      mode: LaunchMode.externalApplication),
                  child: const Text('Abrir en YouTube'),
                ),
            ]),
          ],
        ),
      ),
    );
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
                    ..showSnackBar(const SnackBar(
                        content: Text('Mezclé lo que sigue'),
                        duration: Duration(seconds: 2)));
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

  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          builder: (context, scroll) {
            return ListenableBuilder(
              listenable: Listenable.merge([pb.queue, pb.index, pb.repeat]),
              builder: (context, _) {
                final q = pb.queue.value;
                return Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Cola',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Aleatorio en lo que sigue',
                            icon: const Icon(Icons.shuffle_rounded),
                            onPressed: () =>
                                PlaybackService.instance.queueShuffle(),
                          ),
                          IconButton(
                            tooltip: pb.repeat.value == 0
                                ? 'Repetir: no'
                                : pb.repeat.value == 1
                                    ? 'Repetir la lista'
                                    : 'Repetir esta canción',
                            color: pb.repeat.value == 0
                                ? AppColors.textDim
                                : AppColors.amber,
                            icon: Icon(pb.repeat.value == 2
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded),
                            onPressed: () => PlaybackService.instance
                                .setRepeat((pb.repeat.value + 1) % 3),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: q.isEmpty
                          ? Center(
                              child: Text(
                                'La cola está vacía',
                                style: TextStyle(color: AppColors.textDim),
                              ),
                            )
                          : _queueBody(sheetContext, scroll, q),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  /// Cola en tres partes: «Sonando ahora», «A continuación» (se puede
  /// mover y quitar) y «Ya sonaron» (plegada, en gris).
  Widget _queueBody(BuildContext sheetContext, ScrollController scroll, List<Song> q) {
    final cur = (pb.index.value ?? -1).clamp(-1, q.length - 1);
    final next = cur + 1;
    final upcoming = q.length - next;
    void playAt(int i) {
      PlaybackService.instance.playQueue(List<Song>.of(q), i);
      Navigator.of(sheetContext).pop();
    }

    Widget head(String t, {String? hint}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppLook.title(t),
                  style: TextStyle(
                      fontSize: AppType.label,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: AppColors.amber)),
              if (hint != null)
                Text(hint,
                    style: TextStyle(
                        fontSize: AppType.caption, color: AppColors.textFaint)),
            ],
          ),
        );

    return CustomScrollView(
      controller: scroll,
      slivers: [
        if (cur >= 0) ...[
          SliverToBoxAdapter(child: head('Sonando ahora')),
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                border: Border.all(color: AppColors.red.withValues(alpha: 0.5)),
              ),
              child: MusicCard(song: q[cur], actions: false, onTap: () => Navigator.of(sheetContext).pop()),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: head(
              upcoming > 0 ? 'A continuación · $upcoming' : 'A continuación',
              hint: upcoming > 1
                  ? 'Mantén pulsada una fila para moverla · desliza para quitarla'
                  : null),
        ),
        if (upcoming == 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                pb.repeat.value == 1
                    ? 'Al terminar, vuelve a empezar la lista.'
                    : AutoContinue.on.value
                        ? 'Al terminar, sigo con música parecida.'
                        : 'No hay más canciones después de esta.',
                style: TextStyle(color: AppColors.textDim),
              ),
            ),
          )
        else
          SliverReorderableList(
            itemCount: upcoming,
            onReorder: (a, b) =>
                PlaybackService.instance.queueMove(next + a, next + b),
            itemBuilder: (context, j) {
              final i = next + j;
              final k = ValueKey<String>('$i|${q[i].videoId}|${q[i].title}');
              return ReorderableDelayedDragStartListener(
                key: k,
                index: j,
                child: Dismissible(
                  key: ValueKey<String>('d$k'),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => PlaybackService.instance.queueRemove(i),
                  background: Container(
                    color: AppColors.red.withValues(alpha: 0.33),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    child: const Icon(Icons.delete_outline_rounded),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: MusicCard(song: q[i], actions: false, onTap: () => playAt(i)),
                  ),
                ),
              );
            },
          ),
        if (cur > 0)
          SliverToBoxAdapter(
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text('Ya sonaron · $cur',
                    style: TextStyle(
                        fontSize: AppType.label,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDim)),
                children: [
                  for (var i = cur - 1; i >= 0; i--)
                    Opacity(
                      opacity: 0.6,
                      child: MusicCard(song: q[i], actions: false, onTap: () => playAt(i)),
                    ),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}


class _GroovesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color.fromRGBO(255, 255, 255, 0.07);
    for (var f = 0.52; f < 0.98; f += 0.045) {
      canvas.drawCircle(c, r * f, p);
    }
    final shine = Paint()
      ..shader = SweepGradient(colors: const [
        Color.fromRGBO(255, 255, 255, 0.0),
        Color.fromRGBO(255, 255, 255, 0.10),
        Color.fromRGBO(255, 255, 255, 0.0),
        Color.fromRGBO(255, 255, 255, 0.10),
        Color.fromRGBO(255, 255, 255, 0.0),
      ]).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r * 0.98, shine);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}



/// Punto que late (EN VIVO, «Cargando…»). Quieto si se pidió reducir
/// animaciones.
class _PulseDot extends StatefulWidget {
  final Color color;
  final double size;
  const _PulseDot({required this.color, this.size = 6});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration:
              BoxDecoration(shape: BoxShape.circle, color: widget.color),
        ),
      );
}

/// Punto de la barra de progreso con forma de púa (firma de Clásico).
class _PickThumb extends SliderComponentShape {
  const _PickThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(16, 18);

  @override
  void paint(PaintingContext context, Offset center,
      {required Animation<double> activationAnimation,
      required Animation<double> enableAnimation,
      required bool isDiscrete,
      required TextPainter labelPainter,
      required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required TextDirection textDirection,
      required double value,
      required double textScaleFactor,
      required Size sizeWithOverflow}) {
    final c = context.canvas;
    final s = 1 + 0.25 * activationAnimation.value;
    final w = 7.0 * s, h = 9.0 * s;
    final p = Path()
      ..moveTo(center.dx - w, center.dy - h * 0.55)
      ..quadraticBezierTo(center.dx, center.dy - h * 1.15, center.dx + w,
          center.dy - h * 0.55)
      ..quadraticBezierTo(
          center.dx + w * 0.9, center.dy + h * 0.2, center.dx, center.dy + h)
      ..quadraticBezierTo(center.dx - w * 0.9, center.dy + h * 0.2,
          center.dx - w, center.dy - h * 0.55)
      ..close();
    c.drawShadow(p, Colors.black, 2, false);
    c.drawPath(p, Paint()..color = Colors.white);
  }
}
