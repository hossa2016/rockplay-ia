part of '../home_screen.dart';

class _RecentCard extends StatelessWidget {
  final Song song;
  final VoidCallback onTap;

  const _RecentCard({required this.song, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Dense(child: Pressable(child: _card(context)));
  }

  Widget _card(BuildContext context) {
    return SizedBox(
      width: 140,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SongCover(song,
                size: 140, radius: AppRadius.md, shadow: true),
            const SizedBox(height: 10),
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppType.bodySm),
            ),
            const SizedBox(height: 2),
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption),
            ),
          ],
        ),
      ),
    );
  }
}


class _MixCard extends StatelessWidget {
  final MixDef def;
  final VoidCallback onTap;

  /// Mix diario: collage con fotos de sus artistas en vez del ícono.
  final bool photos;

  const _MixCard({required this.def, required this.onTap, this.photos = false});

  @override
  Widget build(BuildContext context) {
    return Dense(child: Pressable(child: _card(context)));
  }

  Widget _card(BuildContext context) {
    return SizedBox(
      width: 150,
      child: Material(
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: def.colors,
            ),
            borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                if (photos)
                  Positioned.fill(child: _ArtistCollage(def.artists, def.colors))
                else if (context.look.cardPattern) ...[
                Positioned.fill(
                  child: CustomPaint(
                      painter: _hx(context).general
                          ? null
                          : const PickPatternPainter(Swatch.onArtPattern)),
                ),
                Positioned(
                  right: -14,
                  top: -10,
                  child: Transform.rotate(
                    angle: 0.3,
                    child: Icon(def.icon,
                        size: 92, color: Swatch.onArtFaint),
                  ),
                ),
                ],
                const Positioned.fill(
                  child: DecoratedBox(
                      decoration: BoxDecoration(gradient: AppColors.bottomScrim)),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Spacer(),
                      Dense(
                        max: 1.3,
                        child: Text(
                        // El número no queda solo en otro renglón.
                        context.look.title(def.title)
                            .replaceAllMapped(RegExp(r' (\d+)$'), (m) => '\u00A0${m[1]}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontSize: AppType.titleSm,
                            height: 1.05,
                            letterSpacing: context.look.classic && _hx(context).rock ? 0.6 : null),
                      ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        def.subtitle,
                        maxLines: photos ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: AppType.caption,
                            color: Swatch.onArt),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cuatro fotos de artistas (Deezer) en cuadrícula, con velo para leer el
/// texto. Mientras cargan se ve el degradado de la tarjeta.
class _ArtistCollage extends StatefulWidget {
  final List<String> artists;
  final List<Color> colors;
  const _ArtistCollage(this.artists, this.colors);

  @override
  State<_ArtistCollage> createState() => _ArtistCollageState();
}

class _ArtistCollageState extends State<_ArtistCollage> {
  /// Fotos ya usadas por otro mix: así dos tarjetas no repiten la misma.
  static final Set<String> _used = <String>{};
  static final Map<String, List<String>> _cache = {};
  List<String> _pics = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final key = widget.artists.take(8).join('|');
    final hit = _cache[key];
    if (hit != null) {
      _pics = hit;
      return;
    }
    // Sin imágenes en datos móviles si el usuario lo pidió.
    final hx = _hx(context);
    if (await hx.skipImagesNow()) return;
    // En paralelo, no una tras otra.
    final infos = await Future.wait([
      for (final a in widget.artists.take(8))
        hx
            .artist(a)
            .then<ArtistInfo?>((i) => i)
            .catchError((_) => null),
    ]);
    final out = <String>[];
    for (final i in infos) {
      if (i == null || i.picture.isEmpty) continue;
      // Versión mediana (250 px): basta para una celda.
      final u = i.picture.replaceAll(RegExp(r'\d{3,4}x\d{3,4}'), '250x250');
      if (_used.contains(u) || out.contains(u)) continue;
      out.add(u);
      if (out.length == 4) break;
    }
    _used.addAll(out);
    _cache[key] = out;
    if (mounted && out.isNotEmpty) setState(() => _pics = out);
  }

  @override
  Widget build(BuildContext context) {
    if (_pics.isEmpty) return const SizedBox.shrink();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget cell(String u) => SavedImage(u, cacheWidth: (100 * dpr).round());
    final p = _pics;
    // Composición según cuántas fotos hay (sin repetir ninguna).
    final Widget grid = switch (p.length) {
      1 => cell(p[0]),
      2 => Row(children: [Expanded(child: cell(p[0])), Expanded(child: cell(p[1]))]),
      3 => Row(children: [
          Expanded(child: cell(p[0])),
          Expanded(
              child: Column(children: [
            Expanded(child: cell(p[1])),
            Expanded(child: cell(p[2])),
          ])),
        ]),
      _ => Column(children: [
          Expanded(child: Row(children: [Expanded(child: cell(p[0])), Expanded(child: cell(p[1]))])),
          Expanded(child: Row(children: [Expanded(child: cell(p[2])), Expanded(child: cell(p[3]))])),
        ]),
    };
    final tint = widget.colors.isEmpty ? Colors.black : widget.colors.first;
    final deep = widget.colors.length > 1 ? widget.colors.last : Colors.black;
    return Stack(fit: StackFit.expand, children: [
      grid,
      // Velo teñido con el color del mix: cada tarjeta conserva su color.
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tint.withValues(alpha: 0.35), deep.withValues(alpha: 0.9)],
          ),
        ),
      ),
    ]);
  }
}


/// Qué dibuja la miniatura de un acceso rápido.
enum _TileArt { none, mix, favorites, releases, mp3, download, concerts }

/// Acceso rápido de Inicio (2 × 3): miniatura de 56 dp + título.
class _QuickGridTile extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final _TileArt art;
  final List<Color>? colors;
  final Song? song;
  final RadioStation? station;
  /// Artistas del mix: se muestra un mosaico con sus fotos.
  final List<String> artists;

  /// Fuente («Mis MP3», «Mix de …»): las barras salen si es la que suena.
  final String? source;

  const _QuickGridTile({
    this.source,
    required this.label,
    required this.onTap,
    this.art = _TileArt.none,
    this.colors,
    this.song,
    this.station,
    this.artists = const [],
  });

  Widget _thumb(BuildContext context) {
    if (song != null) return SongCover(song!, size: 56, radius: 0);
    if (station != null) {
      return StationLogo(station: station!, size: 56, radius: 0);
    }
    switch (art) {
      case _TileArt.mix:
        return Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(gradient: context.palette.heroGradient),
          child: const Center(child: PickLogo(size: 26)),
        );
      case _TileArt.releases:
        return Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(gradient: context.palette.heroGradient),
          child: Stack(alignment: Alignment.center, children: [
            Icon(Icons.new_releases_rounded, color: context.palette.amber),
            Positioned(
              top: 6,
              right: 6,
              child: ValueListenableBuilder<int>(
                valueListenable: _hx(context).freshReleases,
                builder: (_, n, __) => n == 0
                    ? const SizedBox.shrink()
                    : Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                            color: Colors.white, shape: BoxShape.circle)),
              ),
            ),
          ]),
        );
      case _TileArt.concerts:
        return Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(gradient: context.palette.heroGradient),
          child: Icon(Icons.confirmation_number_rounded,
              color: context.palette.amber),
        );
      case _TileArt.mp3:
      case _TileArt.download:
        return Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(gradient: context.palette.heroGradient),
          child: Icon(
              art == _TileArt.mp3
                  ? Icons.library_music_rounded
                  : Icons.download_for_offline_rounded,
              color: context.palette.amber),
        );
      case _TileArt.favorites:
        return Container(
          width: 56,
          height: 56,
          color: context.palette.redDeep,
          child: const Icon(Icons.favorite_rounded, color: Colors.white),
        );
      case _TileArt.none:
        final c = colors ?? context.palette.cardWine;
        return Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: c)),
          child: artists.isEmpty
              ? null
              : _ArtistCollage(artists, c),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.look.r(AppRadius.sm);
    final glass = context.look.glass;
    return Pressable(
      child: GlassSheen(
      radius: r,
      // Cristal: tarjeta translúcida en vez del gris sólido.
      child: _GlassIf(
      on: glass,
      radius: r,
      child: Material(
        color: glass ? Colors.transparent : context.palette.surfaceHigh,
        borderRadius: BorderRadius.circular(r),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          // La miniatura ocupa todo el alto de la fila (también con letra
          // grande, cuando la fila crece).
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRect(
                child: FittedBox(fit: BoxFit.cover, child: _thumb(context)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              // Letra contenida (máx. 1,15×) para no partir palabras.
              child: Align(
                alignment: Alignment.centerLeft,
                child: Dense(
                  max: 1.3,
                  child: Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: AppType.label,
                          fontWeight: FontWeight.w700,
                          height: 1.2)),
                ),
              ),
            ),
            // Barras pequeñas si esto es lo que suena.
            if (source != null)
              ValueListenableBuilder<String?>(
                valueListenable: nowSource,
                builder: (context, src, _) => src == source
                    ? ValueListenableBuilder<bool>(
                        valueListenable: _hx(context).playing,
                        builder: (context, p, _) => Center(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: PlayingBars(playing: p, size: 16),
                          ),
                        ),
                      )
                    : const SizedBox(width: 6),
              )
            else if (song != null)
              ValueListenableBuilder<Song?>(
                valueListenable: _hx(context).song,
                builder: (context, cur, _) => cur != null &&
                        cur.title == song!.title &&
                        cur.artist == song!.artist
                    ? ValueListenableBuilder<bool>(
                        valueListenable: _hx(context).playing,
                        builder: (context, p, _) => Center(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: PlayingBars(playing: p, size: 16),
                          ),
                        ),
                      )
                    : const SizedBox(width: 6),
              )
            else
              const SizedBox(width: 6),
          ]),
        ),
      ),
      ),
      ),
    );
  }
}

/// Esqueleto de la cuadrícula de accesos mientras carga.
class _QuickSkeleton extends StatelessWidget {
  const _QuickSkeleton();

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 175 / 56,
      children: [
        for (var i = 0; i < 6; i++)
          Shimmer(
            child: Container(
              decoration: BoxDecoration(
                color: glassFill(context, context.palette.surfaceHigh),
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.sm)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Nombre corto para el acceso rápido: sin «.FM», «Radio», «Online»…
/// («Best Of Rock.FM Alternative Rock» → «Best Of Rock»).
String _tileStationName(String n) {
  final cut = n.split(RegExp(r'\.fm\b|\s[-–|·]\s', caseSensitive: false)).first;
  final words = cut
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty &&
          !RegExp(r'^(radio|online|internet|fm|stream|live|en vivo)$',
                  caseSensitive: false)
              .hasMatch(w))
      .toList();
  final out = words.join(' ').trim();
  return out.isEmpty ? n : out;
}

/// Tarjeta de cristal solo en el estilo Cristal.
class _GlassIf extends StatelessWidget {
  final bool on;
  final double radius;
  final bool hero;
  final Widget child;
  const _GlassIf(
      {required this.on,
      required this.radius,
      required this.child,
      this.hero = false});

  @override
  Widget build(BuildContext context) =>
      on ? GlassCardBox(radius: radius, hero: hero, child: child) : child;
}
