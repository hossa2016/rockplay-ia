import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../services/playback_service.dart';
import '../services/cover_color.dart';
import '../theme/app_theme.dart';
import 'cover_art.dart';
import 'liquid_glass.dart';
import 'melt_play_icon.dart';
import 'swipe_change.dart';
import 'player_route.dart';
import '../services/playback_ui.dart';
import '../services/music_mode.dart';
import '../services/radio_now.dart';
import '../core/app_navigator.dart';

/// Etiqueta Hero de la carátula: vuela del mini player al reproductor.
const String kNowPlayingHero = 'now-playing-cover';

/// Mini-reproductor persistente; aparece solo si hay canción.
class MiniPlayer extends StatelessWidget {
  /// Cristal: va dentro de la misma isla que la barra de secciones (sin
  /// vidrio propio y con una línea fina debajo).
  final bool inIsland;
  const MiniPlayer({super.key, this.inIsland = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Song?>(
      valueListenable: PlaybackUi.instance.song,
      builder: (context, song, _) {
        return AnimatedSize(
          duration: AppMotion.reduced(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: song == null
              ? const SizedBox(width: double.infinity)
              : Dense(child: _MiniBody(song: song, inIsland: inIsland)),
        );
      },
    );
  }
}

/// Arrastre vertical acumulado (abrir el reproductor deslizando hacia arriba).
double _miniUp = 0;

class _MiniBody extends StatelessWidget {
  final Song song;
  final bool inIsland;
  const _MiniBody({required this.song, this.inIsland = false});

  @override
  Widget build(BuildContext context) {
    final pb = PlaybackUi.instance;
    return Padding(
      padding: inIsland
          ? const EdgeInsets.fromLTRB(4, 4, 4, 0)
          : const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: FutureBuilder<Color?>(
        // El color sale de la misma carátula que se muestra.
        future: _tintFor(song),
        initialData: CoverColor.peek(SongArtwork.peek(song)),
        builder: (context, snap) => _glassWrap(context, snap.data, inIsland, AnimatedContainer(
          // Sin animación del tinte con «Reducir movimiento».
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 500),
          // Cristal: el vidrio (GlassPanel) pone el fondo y el borde.
          decoration: context.look.glass
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(context.look.r(AppRadius.xl)))
              : BoxDecoration(
            borderRadius: BorderRadius.circular(
                context.look.r(context.look.glass ? AppRadius.xl : AppRadius.lg)),
            border: Border.all(
                color: context.look.coverTint
                    ? AppColors.borderSubtle
                    : context.palette.outline),
            boxShadow: context.look.cardShadow,
            // Minimal: fondo liso; los demás, teñido con la carátula.
            color: context.look.coverTint ? null : context.palette.surface,
            gradient: !context.look.coverTint
                ? null
                : LinearGradient(colors: [
                    Color.lerp(
                            context.palette.surfaceHigh,
                            snap.data == null
                                ? context.palette.surfaceHigh
                                : MusicModeService.general
                                    ? Color.lerp(
                                        snap.data, context.palette.red, 0.5)!
                                    : snap.data!,
                            0.7) ??
                        context.palette.surfaceHigh,
                    context.palette.surfaceHigh,
                  ]),
          ),
          child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(
                context.look.r(context.look.glass ? AppRadius.xl : AppRadius.lg)),
        clipBehavior: Clip.antiAlias,
        // A los lados: sigue al dedo y cambia de canción (o de emisora).
        child: SwipeToChange(
          threshold: 60,
          child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Hacia arriba: abre el reproductor (también despacio).
          onVerticalDragUpdate: (d) => _miniUp += d.delta.dy,
          onVerticalDragStart: (_) => _miniUp = 0,
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -250 || _miniUp < -40) {
              openPlayer(context, fromMini: true);
            }
            _miniUp = 0;
          },
          // TalkBack: los gestos de deslizar también como acciones.
          child: Semantics(
            customSemanticsActions: song.isRadio
                ? null
                : {
                    const CustomSemanticsAction(label: 'Siguiente canción'):
                        PlaybackService.instance.next,
                    const CustomSemanticsAction(label: 'Canción anterior'):
                        PlaybackService.instance.previous,
                    const CustomSemanticsAction(label: 'Ver artista'): () =>
                        AppNavigator.openArtist(context, song.artist),
                  },
          child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            openPlayer(context, fromMini: true);
          },
          // Mantener pulsado: ver el artista.
          onLongPress: song.isRadio
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  AppNavigator.openArtist(context, song.artist);
                },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
                child: Row(
                  children: [
                    Hero(
                      tag: kNowPlayingHero,
                      child: SongCover(song,
                          size: 44, radius: AppRadius.sm),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: AppType.bodySm,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          ValueListenableBuilder<String?>(
                            valueListenable: pb.error,
                            builder: (context, err, _) => ValueListenableBuilder<String?>(
                              valueListenable: pb.status,
                              builder: (context, st, _) => ValueListenableBuilder<(String, String)?>(
                              valueListenable: RadioNow.song,
                              builder: (context, rn, _) {
                              final hasErr = err != null && err.isNotEmpty;
                              // Radio: lo que suena ahora (confirmado con Deezer).
                              final now = song.isRadio ? rn : null;
                              // «Cargando…» va en gris: no es un error.
                              final hasSt = !hasErr && st != null && st.isNotEmpty;
                              final line = Text(
                                hasErr
                                    ? err
                                    : hasSt
                                        ? st
                                        : (now != null ? 'Ahora: ${now.$1} — ${now.$2}' : (song.isRadio ? 'Radio en vivo' : song.artist)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: hasErr
                                      ? context.palette.amber
                                      : context.palette.textDim,
                                ),
                              );
                              // Toda la tarjeta abre el reproductor; el
                              // artista se abre manteniendo pulsado.
                              return line;
                            })),
                          ),
                        ],
                      ),
                    ),
                    ListenableBuilder(
                      listenable: Listenable.merge(
                          [pb.playing, pb.loading, pb.index, pb.queue]),
                      builder: (context, _) {
                        final svc = PlaybackService.instance;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (pb.loading.value)
                              const SizedBox(
                                width: 48,
                                height: 48,
                                child: Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                    ),
                                  ),
                                ),
                              )
                            else
                              IconButton(
                                iconSize: 32,
                                color: Colors.white,
                                tooltip: pb.playing.value ? 'Pausar' : 'Reproducir',
                                icon: AnimatedSwitcher(
                                  duration: AppMotion.of(context, AppMotion.fast),
                                  transitionBuilder: (c, a) =>
                                      ScaleTransition(scale: a, child: c),
                                  child: context.look.glass &&
                                          !AppMotion.reduced(context)
                                      ? MeltPlayIcon(
                                          key: const ValueKey<String>('melt'),
                                          playing: pb.playing.value,
                                          size: 32,
                                          color: Colors.white,
                                        )
                                      : Icon(
                                          pb.playing.value
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          key: ValueKey<bool>(pb.playing.value),
                                        ),
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  pb.playing.value ? svc.pause() : svc.play();
                                },
                              ),
                            IconButton(
                              iconSize: 28,
                              color: Colors.white,
                              disabledColor: context.palette.textFaint,
                              tooltip: 'Siguiente',
                              icon: const Icon(Icons.skip_next_rounded),
                              onPressed: svc.hasNext
                                  ? () {
                                      HapticFeedback.lightImpact();
                                      svc.next();
                                    }
                                  : null,
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable:
                    Listenable.merge([pb.position, pb.duration, pb.song]),
                builder: (context, _) {
                  final radio = pb.song.value?.isRadio ?? false;
                  final total = pb.duration.value?.inMilliseconds ?? 0;
                  final pos = pb.position.value.inMilliseconds;
                  // La radio no tiene avance: la barra queda vacía.
                  final v = radio || total <= 0
                      ? 0.0
                      : (pos / total).clamp(0.0, 1.0);
                  return LinearProgressIndicator(
                    value: v,
                    minHeight: 2.5,
                    // Con portada: la barra toma su color (aclarado para que
                    // se vea sobre el fondo oscuro), como en el reproductor.
                    color: context.look.coverTint && snap.data != null
                        ? HSLColor.fromColor(snap.data!)
                            .withLightness(0.65)
                            .withSaturation(0.7)
                            .toColor()
                        : (context.look.glow || context.look.amp
                            ? context.palette.red
                            : AppColors.text),
                    backgroundColor: context.look.coverTint
                        ? const Color.fromRGBO(255, 255, 255, 0.08)
                        : context.palette.outline,
                  );
                },
              ),
            ],
          ),
        ),
        ),
        ),
        ),
      ),
        )),
      ),
    );
  }
}

/// Cristal: el mini reproductor es una lámina de vidrio teñida con el
/// color de la carátula. Los demás estilos quedan como estaban.
/// En la isla (cambio 3) el vidrio lo pone la isla y aquí va la línea fina
/// que separa la canción de las secciones.
Widget _glassWrap(
        BuildContext context, Color? cover, bool inIsland, Widget child) =>
    !context.look.glass
    ? child
    : inIsland
    ? Column(mainAxisSize: MainAxisSize.min, children: [
        child,
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          child: Divider(
              height: 1,
              thickness: 1,
              color: Colors.white.withValues(alpha: 0.12)),
        ),
      ])
    : GlassPanel(
        radius: context.look.r(AppRadius.xl),
        tint: cover,
        grouped: true,
        realBlur: true,
        child: child);

/// El color de cada carátula se pide una sola vez (antes, en cada
/// reconstrucción del mini reproductor).
final Map<String, Future<Color?>> _tints = {};
Future<Color?> _tintFor(Song song) {
  final k = '${song.artist}|${song.title}|${song.image}';
  if (_tints.length > 40) _tints.clear();
  return _tints[k] ??= SongArtwork.of(song).then(CoverColor.of);
}
