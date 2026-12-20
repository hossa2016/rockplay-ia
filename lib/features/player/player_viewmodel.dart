import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/song.dart';
import '../../services/cover_color.dart';
import '../../services/music_mode.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cover_art.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/sound_repository.dart';
import '../../core/sound_style.dart';
import '../../theme/swatch.dart';

export '../../core/sound_style.dart' show SoundStyle;

/// Datos que el reproductor muestra de la canción que suena. El motor de
/// reproducción (audio, video, pantalla apagada) no pasa por aquí: solo lo
/// que se dibuja.

/// Sin reintentos: si falla, se ve la portada o el título que ya había.
Duration? _noRetry(int _, Object __) => null;

/// Carátula validada de una canción ('' = se usa el recorte del video).
final songArtProvider =
    FutureProvider.autoDispose.family<String, Song>((ref, song) async {
  if (song.isRadio) return '';
  final u = await SongArtwork.of(song);
  return SongArtwork.isReal(u) ? u : '';
}, retry: _noRetry);

/// Título, artista y álbum corregidos de una canción.
final trackInfoProvider = FutureProvider.autoDispose
    .family<TrackInfo?, ({String artist, String title})>(
        (ref, k) => ref.read(catalogRepositoryProvider).trackInfo(k.artist, k.title),
        retry: _noRetry);

/// Color dominante de una portada (null si no hay o no se pudo leer).
final coverColorProvider = FutureProvider.autoDispose
    .family<Color?, String>((ref, url) => CoverColor.of(url), retry: _noRetry);

/// Lo que el reproductor sabe de la canción que suena.
class PlayerTrack {
  /// Carátula validada ('' = recorte del video).
  final String art;
  final TrackInfo? info;
  const PlayerTrack({this.art = '', this.info});
}

/// Carátula e información de [song]. Mientras la carátula llega se usa la
/// que ya estaba guardada.
final playerTrackProvider =
    Provider.autoDispose.family<PlayerTrack, Song>((ref, song) {
  if (song.isRadio) return const PlayerTrack();
  final peek = SongArtwork.peek(song);
  final art = ref.watch(songArtProvider(song)).value ??
      (SongArtwork.isReal(peek) ? peek : '');
  final info = ref
      .watch(trackInfoProvider((artist: song.artist, title: song.title)))
      .value;
  return PlayerTrack(art: art, info: info);
});

/// Color de acento para [url] (botón de play, barra y ondas). null mientras
/// se calcula y no hay uno guardado: se mantiene el anterior.
final playerAccentProvider =
    Provider.autoDispose.family<Color?, String>((ref, url) {
  final general = ref.watch(musicModeProvider) == MusicMode.general;
  final c = ref.watch(coverColorProvider(url));
  if (c.hasValue) return PlayerLogic.readable(c.value, general: general);
  final peek = CoverColor.peek(url);
  return peek == null ? null : PlayerLogic.readable(peek, general: general);
});

/// Aspecto según el sonido de lo que suena (fondo, acento, letra).
final soundStyleProvider = Provider.autoDispose<SoundStyle>((ref) {
  final r = ref.watch(soundRepositoryProvider);
  void changed() => ref.invalidateSelf();
  r.changes.addListener(changed);
  ref.onDispose(() => r.changes.removeListener(changed));
  return SoundStyle.of(r.preset);
});

/// Reglas del reproductor, sin estado de pantalla.
class PlayerLogic {
  PlayerLogic._();

  /// Portada de la que sale el color: la de Deezer si ya llegó.
  static String accentUrl(Song song, String art) =>
      !song.isRadio && art.isNotEmpty ? art : song.image;

  /// [c] aclarado para que se lea sobre fondo oscuro. Grises, y en rock los
  /// tonos fríos, quedan en el rojo de la marca; en Pulso se mezcla con el
  /// violeta para no salirse de la paleta.
  /// [c] con la saturación multiplicada por [k] (aspecto según el género).
  static Color saturate(Color c, double k) {
    final h = HSLColor.fromColor(c);
    return h.withSaturation((h.saturation * k).clamp(0.0, 1.0)).toColor();
  }

  static Color readable(Color? c, {required bool general}) {
    if (c == null) return AppColors.red;
    final h = HSLColor.fromColor(c);
    // Croma real (no la saturación HSL, que se dispara en los casi negros).
    final r = (c.r * 255), g = (c.g * 255), b = (c.b * 255);
    final chroma =
        ([r, g, b].reduce(math.max) - [r, g, b].reduce(math.min)) / 255;
    if (chroma < 0.10 || h.saturation < 0.18) return AppColors.red; // gris
    // En rock solo tonos cálidos (rojos, naranjas, ámbar); si no, el rojo.
    if (!general && h.hue > 50 && h.hue < 330) return AppColors.red;
    final c2 = h
        .withSaturation(h.saturation.clamp(0.55, 0.9))
        .withLightness(h.lightness.clamp(0.52, 0.62))
        .toColor();
    return general ? Color.lerp(c2, Swatch.pulseVioletBright, 0.5)! : c2;
  }
}
