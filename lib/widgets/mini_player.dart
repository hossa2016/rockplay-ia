import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../services/playback_service.dart';
import '../services/cover_color.dart';
import '../theme/app_theme.dart';
import 'cover_art.dart';
import 'liquid_glass.dart';
import 'swipe_change.dart';
import 'player_route.dart';
import 'playback_ui.dart';
import '../services/music_mode.dart';
import '../services/radio_now.dart';
import '../screens/artist_screen.dart';

/// Etiqueta Hero de la carátula: vuela del mini player al reproductor.
const String kNowPlayingHero = 'now-playing-cover';

/// Mini-reproductor persistente; aparece solo si hay canción.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Song?>(
      valueListenable: PlaybackUi.instance.song,
      builder: (context, song, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: song == null
              ? const SizedBox(width: double.infinity)
              : Dense(child: _MiniBody(song: song)),
        );
      },
    );
  }
}

/// Arrastre vertical acumulado (abrir el reproductor deslizando hacia arriba).
double _miniUp = 0;

class _MiniBody extends StatelessWidget {
  final Song song;
  const _MiniBody({required this.song});

  @override
  Widget build(BuildContext context) {
    final pb = PlaybackUi.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: FutureBuilder<Color?>(
        // El color sale de la misma carátula que se muestra.
        future: SongArtwork.of(song).then(CoverColor.of),
        initialData: CoverColor.peek(SongArtwork.peek(song)),
        builder: (context, snap) => _glassWrap(snap.data, AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          // Cristal: el vidrio (GlassPanel) pone el fondo y el borde.
          decoration: AppLook.glass
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(AppLook.r(AppRadius.xl)))
              : BoxDecoration(
            borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
            border: Border.all(
                color: AppLook.coverTint
                    ? AppColors.borderSubtle
                    : AppColors.outline),
            boxShadow: AppShadow.card,
            // Minimal: fondo liso; los demás, teñido con la carátula.
            color: AppLook.coverTint ? null : AppColors.surface,
            gradient: !AppLook.coverTint
                ? null
                : LinearGradient(colors: [
                    Color.lerp(
                            AppColors.surfaceHigh,
                            snap.data == null
                                ? AppColors.surfaceHigh
                                : MusicModeService.general
                                    ? Color.lerp(
                                        snap.data, AppColors.red, 0.5)!
                                    : snap.data!,
                            0.7) ??
                        AppColors.surfaceHigh,
                    AppColors.surfaceHigh,
                  ]),
          ),
          child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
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
              openPlayer(context);
            }
            _miniUp = 0;
          },
          child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            openPlayer(context);
          },
          // Mantener pulsado: ver el artista.
          onLongPress: song.isRadio
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ArtistScreen(name: song.artist)));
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
                                        : (now != null ? 'Ahora: ${now.$1} — ${now.$2}' : (song.isRadio ? 'Radio en vivo' : '${song.artist} ›')),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: hasErr
                                      ? AppColors.amber
                                      : AppColors.textDim,
                                ),
                              );
                              // El artista se puede tocar: abre su página
                              // (el resto del mini reproductor abre el
                              // reproductor completo).
                              if (hasErr || hasSt || song.isRadio || now != null) {
                                return line;
                              }
                              return Semantics(
                                button: true,
                                label: 'Ver artista ${song.artist}',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                            builder: (_) => ArtistScreen(
                                                name: song.artist)));
                                  },
                                  // Zona de toque de todo el ancho y más alta
                                  // que el texto (también: mantener pulsado
                                  // el mini reproductor).
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 7),
                                      child: line,
                                    ),
                                  ),
                                ),
                              );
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
                                  child: Icon(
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
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([pb.position, pb.duration]),
                builder: (context, _) {
                  final total = pb.duration.value?.inMilliseconds ?? 0;
                  final pos = pb.position.value.inMilliseconds;
                  final v = total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0);
                  return LinearProgressIndicator(
                    value: v,
                    minHeight: 2.5,
                    color: AppLook.glow || AppLook.amp
                        ? AppColors.red
                        : AppColors.text,
                    backgroundColor: AppLook.coverTint
                        ? const Color.fromRGBO(255, 255, 255, 0.08)
                        : AppColors.outline,
                  );
                },
              ),
            ],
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
Widget _glassWrap(Color? cover, Widget child) => AppLook.glass
    ? GlassPanel(radius: AppLook.r(AppRadius.xl), tint: cover, child: child)
    : child;
