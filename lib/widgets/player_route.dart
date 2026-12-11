import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../core/app_navigator.dart';
import '../services/playback_service.dart';
import '../services/playback_ui.dart';
import '../services/recent_sources.dart';

/// Ruta que sube desde abajo hacia la pantalla de reproducción.
Route<void> playerRoute() {
  return PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondary) => AppNavigator.playerPage(),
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

void openPlayer(BuildContext context) {
  Navigator.of(context).push(playerRoute());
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
