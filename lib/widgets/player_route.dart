import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/song.dart';
import '../core/app_routes.dart';
import '../services/playback_service.dart';
import '../services/playback_ui.dart';
import '../services/app_style.dart';
import '../services/recent_sources.dart';
import '../theme/app_theme.dart';

/// Página del reproductor. Sube desde abajo; si llega [from] (estilo Cristal,
/// desde el mini reproductor) sale de ahí como una gota.
Page<void> playerPage(LocalKey key, Rect? from, Widget player) => from == null
    ? _slidePage(key, player)
    : _dropPage(key, from, player);

Page<void> _slidePage(LocalKey key, Widget player) {
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    child: player,
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
            .animate(curved),
        child: child,
      );
    },
  );
}

/// [fromMini]: se abrió desde el mini reproductor. En el estilo Cristal
/// el reproductor sale de ahí como una gota que se estira (si no se pidió
/// reducir movimiento ni transparencia).
void openPlayer(BuildContext context, {bool fromMini = false}) {
  Rect? from;
  if (fromMini &&
      context.look.glass &&
      !AppMotion.reduced(context) &&
      !AppStyleService.reduceGlass.value) {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      from = box.localToGlobal(Offset.zero) & box.size;
    }
  }
  context.router.openPlayer(from: from);
}

/// Estilo Cristal: el reproductor crece desde el mini reproductor [from]
/// como una gota (se pasa un poco y vuelve) y su contenido aparece al
/// final; al cerrar se encoge de vuelta.
Page<void> _dropPage(LocalKey key, Rect from, Widget player) {
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: const Duration(milliseconds: 520),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    child: player,
    transitionsBuilder: (context, animation, secondary, child) {
      final grow = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      final show = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.35, 0.8, curve: Curves.easeOut),
        reverseCurve: const Interval(0.3, 0.7, curve: Curves.easeIn),
      );
      return AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final size = MediaQuery.sizeOf(context);
          final t = grow.value;
          final rect = Rect.lerp(from, Offset.zero & size, t)!;
          final r = (22 * (1 - t)).clamp(0.0, 22.0);
          return ClipRRect(
            clipper: _RectClip(rect, r),
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(color: context.palette.bg),
              Opacity(opacity: show.value.clamp(0.0, 1.0), child: child),
            ]),
          );
        },
      );
    },
  );
}

class _RectClip extends CustomClipper<RRect> {
  final Rect rect;
  final double radius;
  const _RectClip(this.rect, this.radius);

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_RectClip old) => old.rect != rect || old.radius != radius;
}

Future<void> _safePlay(List<Song> songs, int index) async {
  try {
    await PlaybackService.instance.playQueue(songs, index);
  } catch (_) {
    // El error se refleja en PlaybackService.error.
  }
}

/// Arranca la cola. La pantalla completa solo se abre la primera vez (cuando
/// no sonaba nada) o si [openFull] es true; después basta el mini player,
/// así no se corta la navegación por los resultados.
/// De dónde viene lo que suena («TU MIX», «LISTA: VIAJE»…). Lo muestra el
/// reproductor en «SONANDO DESDE».
final ValueNotifier<String?> nowSource = ValueNotifier<String?>(null);

void playSongs(BuildContext context, List<Song> songs, int index,
    {bool? openFull, String? source}) {
  if (songs.isEmpty || index < 0 || index >= songs.length) return;
  nowSource.value = source;
  // Para los accesos rápidos de Inicio («lo último que pusiste»). Tus MP3
  // completos (miles) se recuerdan por su nombre, sin guardar la lista.
  RecentSources.instance.add(source, songs);
  final first = PlaybackUi.instance.song.value == null;
  HapticFeedback.mediumImpact();
  _safePlay(List<Song>.of(songs), index);
  if (openFull ?? first) openPlayer(context);
}
