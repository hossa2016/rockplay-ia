import 'dart:async';
import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/data_saver.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';
import '../services/song_artwork.dart';

export '../services/song_artwork.dart';

/// Portada con esquinas redondeadas y placeholder elegante.
/// Debe recibir tamaño ([size]) o restricciones ajustadas del padre.
class CoverArt extends StatelessWidget {
  final String url;
  final double? size;
  final double radius;
  final bool shadow;

  /// Texto (artista o título) para dar identidad al placeholder.
  final String? seed;

  /// Ícono del placeholder en vez de la inicial (p. ej. radio).
  final IconData? icon;

  const CoverArt({
    super.key,
    required this.url,
    this.size,
    this.radius = 10,
    this.shadow = false,
    this.seed,
    this.icon,
  });

  static List<List<Color>> _tones(AppPalette p) {
    // Amplificador y Minimal: rellenos en los tonos de su paleta.
    if (p.minimal || p.amp) {
      return [
        for (final c in p.cards.take(5))
          [Color.lerp(c.first, p.bg, 0.35)!, p.surface],
      ];
    }
    return p.general ? _tonesPulso : _tonesRock;
  }

  static const List<List<Color>> _tonesPulso = [
    [Color(0xFF3A2C8C), Color(0xFF15142A)],
    [Color(0xFF233E7A), Color(0xFF111628)],
    [Color(0xFF14505A), Color(0xFF0E1A20)],
    [Color(0xFF4A2A6E), Color(0xFF16122A)],
    [Color(0xFF2A2A3A), Color(0xFF111118)],
  ];

  static const List<List<Color>> _tonesRock = [
    [Color(0xFF6B1A16), Color(0xFF17171E)],
    [Color(0xFF7A2A22), Color(0xFF1A1114)],
    [Color(0xFF5A3A12), Color(0xFF17171E)],
    [Color(0xFF3A1A24), Color(0xFF14141A)],
    [Color(0xFF2A2A33), Color(0xFF111116)],
  ];

  Widget _placeholder(BuildContext context) {
    final s = (seed ?? '').trim();
    var h = 0;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final tones = _tones(context.palette);
    final tone = tones[h % tones.length];
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: tone,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final side = box.maxWidth.isFinite && box.maxHeight.isFinite
              ? (box.maxWidth < box.maxHeight ? box.maxWidth : box.maxHeight)
              : 48.0;
          if (s.isEmpty || icon != null) {
            return Center(
              child: Icon(
                icon ?? Icons.music_note_rounded,
                size: side * 0.42,
                color: MusicModeService.general
                    ? AppColors.text.withValues(alpha: 0.6)
                    : context.palette.amber.withValues(alpha: 0.65),
              ),
            );
          }
          return Center(
            child: Text(
              s.substring(0, 1).toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: context.type.head,
                fontWeight: FontWeight.w700,
                fontVariations: const [FontVariation('wght', 700)],
                fontSize: side * 0.5,
                height: 1.0,
                color: MusicModeService.general
                    ? AppColors.text.withValues(alpha: 0.6)
                    : context.palette.amber.withValues(alpha: 0.7),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget image = url.isEmpty
        ? _placeholder(context)
        : _CoverImage(url: url, placeholder: _placeholder(context), size: size);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: context.palette.surfaceHigh,
        boxShadow: shadow ? context.look.cardShadow : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: image,
      ),
    );
  }
}

/// Imagen con caché en disco (ver DataSaver).
class _CoverImage extends StatefulWidget {
  final String url;
  final Widget placeholder;
  final double? size;
  const _CoverImage({required this.url, required this.placeholder, this.size});

  @override
  State<_CoverImage> createState() => _CoverImageState();
}

class _CoverImageState extends State<_CoverImage> {
  late Future<ImageProvider?> _f;
  /// Última imagen mostrada: se mantiene mientras carga la nueva (sin
  /// parpadeo al llegar una carátula mejor).
  ImageProvider? _last;

  @override
  void initState() {
    super.initState();
    _f = DataSaver.instance.image(widget.url);
  }

  @override
  void didUpdateWidget(covariant _CoverImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _f = DataSaver.instance.image(widget.url);
    }
  }

  /// Decodifica al tamaño en que se muestra (no 600×600 para 44 dp).
  ImageProvider _sized(ImageProvider p) {
    final s = widget.size;
    if (s == null || s <= 0) return p;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    return ResizeImage.resizeIfNeeded((s * dpr).round(), null, p);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider?>(
      future: _f,
      builder: (context, snap) {
        final p = snap.data != null ? _sized(snap.data!) : _last;
        if (p == null) return widget.placeholder;
        if (snap.data != null) _last = p;
        return Image(
          image: p,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (context, error, stack) => widget.placeholder,
        );
      },
    );
  }
}


/// [CoverArt] para una canción, con la carátula de [SongArtwork].
class SongCover extends StatelessWidget {
  const SongCover(this.song,
      {super.key,
      this.size,
      this.radius = 10,
      this.shadow = false,
      this.lookup = true});
  final Song song;

  /// false: solo lo ya guardado, sin buscar en internet (filas de listas
  /// largas de MP3: antes cada fila buscaba en Deezer e iTunes).
  final bool lookup;
  final double? size;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    // Emisora: su logo (favicon) o un ícono de radio; nunca la inicial del
    // artista que suena («M» de My Chemical Romance).
    if (song.isRadio) {
      return CoverArt(
          key: ValueKey('radio|${song.image}'),
          url: song.image,
          size: size,
          radius: radius,
          shadow: shadow,
          seed: song.title,
          icon: Icons.radio_rounded);
    }
    if (!lookup) {
      return CoverArt(
          url: SongArtwork.peek(song),
          size: size,
          radius: radius,
          shadow: shadow,
          seed: song.artist);
    }
    return _cover();
  }

  Widget _cover() => FutureBuilder<String>(
        key: ValueKey('${song.artist}|${song.title}|${song.image}'),
        future: SongArtwork.of(song),
        initialData: SongArtwork.peek(song),
        builder: (context, snap) => CoverArt(
            url: snap.data ?? song.image,
            size: size,
            radius: radius,
            shadow: shadow,
            seed: song.artist),
      );
}


/// Imagen de internet que pasa por la caché en disco de [DataSaver] (y
/// respeta «sin imágenes con datos móviles»). Antes la portada grande del
/// reproductor se volvía a bajar aunque la carátula ya estuviera guardada.
class SavedImage extends StatefulWidget {
  const SavedImage(this.url,
      {super.key, this.fit = BoxFit.cover, this.cacheWidth, this.error});
  final String url;
  final BoxFit fit;
  final int? cacheWidth;
  final Widget? error;

  @override
  State<SavedImage> createState() => _SavedImageState();
}

class _SavedImageState extends State<SavedImage> {
  late Future<ImageProvider?> _f = DataSaver.instance.image(widget.url);

  @override
  void didUpdateWidget(covariant SavedImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _f = DataSaver.instance.image(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    final err = widget.error ?? const SizedBox.shrink();
    return FutureBuilder<ImageProvider?>(
      future: _f,
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) {
          return snap.connectionState == ConnectionState.done
              ? err
              : const SizedBox.shrink();
        }
        return Image(
          image: widget.cacheWidth == null
              ? p
              : ResizeImage(p, width: widget.cacheWidth),
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => err,
        );
      },
    );
  }
}
