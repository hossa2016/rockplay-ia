import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/playback_service.dart';
import '../services/radio_service.dart';
import '../services/playback_ui.dart';
import 'player_route.dart';

// Lo que se usa para poner una emisora desde cualquier parte (antes vivía en
// radio_screen.dart y los widgets importaban esa pantalla, armando un ciclo).

/// Logo de emisora con placeholder (inicial en ámbar) si falta o falla.
class StationLogo extends StatelessWidget {
  final RadioStation station;
  final double size;
  final double radius;
  const StationLogo(
      {super.key, required this.station, this.size = 48, this.radius = 10});

  /// Sin logo: color propio de cada emisora (siempre el mismo) con sus
  /// iniciales, para distinguirlas de un vistazo.
  Widget _placeholder() {
    final name = station.name.trim();
    final words = name
        .split(RegExp(r'[\s\-_.]+'))
        .where((w) => w.isNotEmpty && RegExp(r'[A-Za-z0-9À-ÿ]').hasMatch(w[0]))
        .toList();
    final ini = words.isEmpty
        ? '♪'
        : (words.length == 1
                ? words.first.substring(0, words.first.length.clamp(1, 2))
                : '${words[0][0]}${words[1][0]}')
            .toUpperCase();
    var h = 0;
    for (final r in name.runes) {
      h = (h * 31 + r) & 0x7fffffff;
    }
    final hue = (h % 360).toDouble();
    final c1 = HSLColor.fromAHSL(1, hue, 0.55, 0.42).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 40) % 360, 0.60, 0.28).toColor();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c1, c2],
        ),
      ),
      child: Icon(Icons.radio_rounded,
          size: size * 0.46,
          color: Colors.white.withValues(alpha: 0.9),
          semanticLabel: ini),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (station.favicon.isEmpty) return _placeholder();
    // Fondo claro detrás: un logo transparente u oscuro ya no queda como
    // un hueco negro.
    final px = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: Colors.white.withValues(alpha: 0.10),
        child: Image.network(
        station.favicon,
        width: size,
        height: size,
        cacheWidth: px,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _placeholder(),
        loadingBuilder: (c, child, p) => p == null ? child : _placeholder(),
      ),
      ),
    );
  }
}

/// ¿Está sonando esta emisora ahora?
bool stationIsCurrent(RadioStation s) =>
    PlaybackUi.instance.song.value?.query == 'radio:${s.id}';

/// Cola de canciones que sonaba antes de poner la radio, para volver a ella.
class SongQueueMemory {
  SongQueueMemory._();
  static final ValueNotifier<List<Song>?> queue =
      ValueNotifier<List<Song>?>(null);
  static int index = 0;
  static Duration position = Duration.zero;

  static void saveIfSongs() {
    final pb = PlaybackUi.instance;
    final cur = pb.song.value;
    final q = pb.queue.value;
    if (cur == null || cur.isRadio || q.isEmpty) return;
    queue.value = List<Song>.of(q);
    index = (pb.index.value ?? 0).clamp(0, q.length - 1);
    position = pb.position.value;
  }

  static Future<void> resume() async {
    final q = queue.value;
    if (q == null || q.isEmpty) return;
    queue.value = null;
    nowSource.value = null;
    await PlaybackService.instance.playQueue(q, index);
    if (position > const Duration(seconds: 5)) {
      await PlaybackService.instance.seek(position);
    }
  }
}

void playStation(BuildContext context, RadioStation s) {
  SongQueueMemory.saveIfSongs();
  RadioService.instance.setLast(s);
  playSongs(context, [s.toSong()], 0, source: 'Radio en vivo');
}

