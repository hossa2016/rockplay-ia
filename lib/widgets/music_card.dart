import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../services/playback_service.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../theme/app_theme.dart';
import 'cover_art.dart';
import '../services/playback_ui.dart';
import 'song_actions.dart';
import 'liquid_glass.dart';

/// Fila de canción con portada, resaltada si es la que suena.
class MusicCard extends StatelessWidget {
  final Song song;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool actions;

  const MusicCard({
    super.key,
    required this.song,
    required this.onTap,
    this.trailing,
    this.actions = true,
  });

  static final RegExp _yearEnd = RegExp(r'\s*\(((?:19|20)\d{2})\)\s*$');

  /// MP3 propios: el año que se añadió al título va al lado del artista
  /// («7 Seconds (Ft Neneh Cherry) (1994)» se leía cortado).
  String get _shownTitle => song.query.startsWith('local:')
      ? song.title.replaceFirst(_yearEnd, '')
      : song.title;

  String? get _year => song.query.startsWith('local:')
      ? _yearEnd.firstMatch(song.title)?.group(1)
      : null;

  @override
  Widget build(BuildContext context) {
    final pb = PlaybackUi.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([pb.song, pb.playing]),
      builder: (context, _) {
        final cur = pb.song.value;
        final isCurrent =
            cur != null && cur.title == song.title && cur.artist == song.artist;
        // Sin ▶ redundante (toda la fila ya reproduce): la que suena muestra
        // el ecualizador; el menú ⋮ va aparte.
        final Widget end = trailing ??
            (isCurrent
                // Ecualizador: ámbar si suena, gris si está en pausa (antes
                // un ícono de pausa que contradecía al mini player).
                ? Semantics(
                    label: pb.playing.value ? 'Sonando' : 'En pausa',
                    child: PlayingBars(playing: pb.playing.value))
                : const SizedBox.shrink());
        // Cristal: cada fila es una lámina de vidrio (antes las filas eran
        // planas y Mi música, Buscar y las listas no se veían de Cristal).
        final glass = glassOn(context);
        final rr = BorderRadius.circular(context.look.r(AppRadius.md));
        final card = Material(
          color: glass
              ? glassFill(context, context.palette.surface)
              : Colors.transparent,
          shape: glass
              ? RoundedRectangleBorder(
                  borderRadius: rr,
                  side: BorderSide(
                      color: glassEdge(context, context.palette.outline)))
              : null,
          clipBehavior: glass ? Clip.antiAlias : Clip.none,
          child: InkWell(
            onTap: onTap,
            onLongPress:
                actions ? () => showSongActions(context, song) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Row(
                children: [
                  // MP3 propios: la carátula se busca al sonar, no por fila.
                  SongCover(song,
                      size: 56,
                      radius: 8,
                      lookup: !song.query.startsWith('local:')),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _shownTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppType.body,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                            // En pausa, título neutro: el estado lo dicen las
                            // barras (quietas) y no solo el color.
                            color: isCurrent && pb.playing.value
                                ? context.palette.amber
                                : AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _year == null
                              ? song.artist
                              : '${song.artist} · $_year',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: AppType.label,
                            color: context.palette.textDim,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  end,
                  if (actions && trailing == null)
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: 'Más opciones',
                        icon: Icon(Icons.more_vert_rounded,
                            color: context.palette.textDim),
                        onPressed: () => showSongActions(context, song),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        final tile = glass
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: card)
            : card;
        if (!actions) return tile;
        return Dismissible(
          key: ValueKey<String>('mc-${song.videoId}-${song.title}-${song.artist}'),
          direction: DismissDirection.startToEnd,
          confirmDismiss: (_) async {
            unawaited(HapticFeedback.mediumImpact());
            unawaited(PlaybackService.instance.queuePlayNext(song));
            ScaffoldMessenger.maybeOf(context)
              ?..clearSnackBars()
              ..showSnackBar(const SnackBar(
                  content: Text('Sonará a continuación'),
                  duration: Duration(seconds: 2)));
            return false;
          },
          background: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 24),
            color: context.palette.red.withValues(alpha: 0.18),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.queue_play_next_rounded, color: context.palette.amber),
              SizedBox(width: 10),
              Text('A continuación',
                  style: TextStyle(
                      color: context.palette.amber, fontWeight: FontWeight.w700)),
            ]),
          ),
          // TalkBack: deslizar también como acción.
          child: Semantics(
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Sonar a continuación'): () =>
                  PlaybackService.instance.queuePlayNext(song),
            },
            child: tile,
          ),
        );
      },
    );
  }
}


/// Barras de reproducción: se mueven al sonar; en pausa quedan bajas, quietas
/// y en gris (el estado no depende solo del color).
class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, required this.playing, this.size = 22});
  final bool playing;
  final double size;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

/// Reloj compartido de las barritas: 8 cuadros por segundo para todas,
/// y quieto con la app en fondo. Antes cada barrita pedía un cuadro en cada
/// refresco de pantalla (60–120 Hz), también con el video oculto detrás.
class _BarsClock {
  static final ValueNotifier<double> t = ValueNotifier<double>(0);
  static int _users = 0;
  static Timer? _timer;
  static AppLifecycleListener? _life;

  static bool get _fg =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
      AppLifecycleState.resumed;

  static void _sync() {
    if (_users > 0 && _fg) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 125), (_) {
        t.value = (t.value + 0.125 / 0.9) % 1.0;
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  static void add() {
    _users++;
    _life ??= AppLifecycleListener(onStateChange: (_) => _sync());
    _sync();
  }

  static void remove() {
    _users--;
    _sync();
  }
}

class _PlayingBarsState extends State<PlayingBars> {
  bool _on = false;
  // Animación con el reloj compartido; quieta si está tapada o en pausa.
  ValueNotifier<double> get _c => _BarsClock.t;

  @override
  void didUpdateWidget(covariant PlayingBars old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    // Lee «reducir animaciones» igual que el resto de la app (MediaQuery).
    final want = widget.playing &&
        !AppMotion.reduced(context) &&
        TickerMode.valuesOf(context).enabled;
    if (want == _on) return;
    _on = want;
    want ? _BarsClock.add() : _BarsClock.remove();
  }

  @override
  void dispose() {
    if (_on) _BarsClock.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.playing ? context.palette.amber : context.palette.textFaint;
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          const phases = [0.0, 0.35, 0.7];
          // En pausa: escalonadas y quietas (no tres puntos iguales que
          // parezcan un menú).
          const still = [0.45, 0.85, 0.6];
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < phases.length; i++)
                Container(
                  width: s / 6,
                  margin: EdgeInsets.symmetric(horizontal: s / 24),
                  height: widget.playing
                      ? s * (0.3 + 0.7 * (0.5 + 0.5 * math.sin(2 * math.pi * (_c.value + phases[i]))))
                      : s * still[i],
                  decoration: BoxDecoration(
                      color: color, borderRadius: BorderRadius.circular(2)),
                ),
            ],
          );
        },
      ),
    );
  }
}
