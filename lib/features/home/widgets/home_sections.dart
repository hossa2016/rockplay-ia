part of '../home_screen.dart';

extension _HomeSections on _HomeTabState {
  Widget _dailyRow() {
    // Se renuevan solos al cambiar el día (a las 5 a. m.).
    final daily = ref.watch(dailyMixesProvider(homeMixDay()));
    return Builder(
      builder: (context) {
        final l = daily.value ?? const <MixDef>[];
        if (daily.isLoading && !daily.hasValue) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionTitle('Tus mixes diarios'),
            SizedBox(height: rowHeight(context, 176), child: const SkeletonRow(itemWidth: 150, coverHeight: 150)),
          ]);
        }
        // Sin tarjetas no se muestra ni el título.
        if (l.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionTitle('Tus mixes diarios'),
          SizedBox(
          height: rowHeight(context, 176),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: l.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final m = l[i];
              return _MixCard(
                def: m,
                photos: true,
                onTap: () => _openMix(m.title, m.subtitle, m.colors,
                    _hx(context).mix(m.artists, pick: 40, perArtist: 6)),
              );
            },
          ),
        ),
        ]);
      },
    );
  }

  /// «Seguir con <última emisora>»; si nunca has oído radio, no se muestra
  /// (la radio sigue en Buscar › Radio).
  Widget _quickAccess() {
    // Se recalcula cuando cambia la última emisora.
    return ValueListenableBuilder<int>(
      valueListenable: _hx(context).radioLastChanged,
      builder: (context, v, _) {
        // …y cuando pones a sonar otra lista o mix.
        return ValueListenableBuilder<List<RecentSource>>(
          valueListenable: _hx(context).recents,
          builder: (context, _, __) => _quickInner(),
        );
      },
    );
  }

  Widget _quickInner() {
    final lastRadio = ref.watch(lastRadioProvider);
    return Builder(
      builder: (context) {
        if (_loading) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _QuickSkeleton(),
          );
        }
        final st = lastRadio.value;
        final hour = _hourMixes().first;
        // La canción que suena ya está en el mini reproductor: no se repite.
        final rec = _recentNotPlaying;
        // «Lo último que pusiste»: listas, mixes, álbumes, tus MP3 y la
        // emisora. Nada de lo que ya sale más abajo en Inicio.
        final recents = [
          for (final r in _hx(context).recents.value)
            // Lo que ya tiene tarjeta propia en Inicio no se repite.
            if (r.title != 'Tu mix' && !_dailyTitles.contains(r.title)) r
        ].take(5);
        final tiles = <Widget>[
          for (final r in recents)
            _QuickGridTile(
              label: r.title,
              source: r.title,
              art: r.title == 'Mis MP3'
                  ? _TileArt.mp3
                  : r.title == 'Descargadas'
                      ? _TileArt.download
                      : _TileArt.none,
              // Mix de un artista: mosaico con su foto. Si ninguna canción
              // trae imagen (p. ej. la lista del Asistente), mosaico con
              // sus primeros artistas en vez de un cuadro vacío.
              artists: r.title.startsWith('Mix de ')
                  ? [r.title.substring(7)]
                  : _firstWithImage(r.songs) == null
                      ? _firstArtists(r.songs)
                      : const [],
              song: r.title == 'Mis MP3' ||
                      r.title == 'Descargadas' ||
                      r.title.startsWith('Mix de ')
                  ? null
                  : _firstWithImage(r.songs),
              onTap: () {
                // Se arman de nuevo (no la lista vieja guardada).
                if (r.title == 'Mis MP3' || r.title == 'Descargadas') {
                  final all = [
                    ..._hx(context).downloads(mp3: r.title == 'Mis MP3')
                  ]..shuffle();
                  if (all.isNotEmpty) {
                    playSongs(context, all, 0, source: r.title);
                    return;
                  }
                }
                if (r.title.startsWith('Mix de ')) {
                  openArtistMix(context, r.title.substring(7));
                  return;
                }
                playSongs(context, r.songs, 0, source: r.title);
              },
            ),
        ];
        if (st != null) {
          final t = _QuickGridTile(
            label: _tileStationName(st.shortName),
            station: st,
            onTap: () => playStation(context, st),
          );
          // La emisora entra entre las primeras si hay pocas fuentes.
          tiles.insert(tiles.length < 3 ? tiles.length : 3, t);
        }
        // Sin historial todavía: ideas para empezar.
        if (tiles.length < 4) {
          tiles.add(_QuickGridTile(
            label: hour.title,
            colors: hour.colors,
            artists: hour.artists,
            onTap: () => _openMix(hour.title, hour.subtitle, hour.colors,
                _hx(context).genreMix(hour)),
          ));
        }
        if (tiles.length < 4) {
          tiles.add(_QuickGridTile(
            label: 'Lo nuevo',
            art: _TileArt.releases,
            onTap: _openReleases,
          ));
        }
        if (tiles.length < 4 && rec.isNotEmpty) {
          tiles.add(_QuickGridTile(
            label: rec.first.title,
            song: rec.first,
            onTap: () => playSongs(context, rec, 0, source: 'Seguir escuchando'),
          ));
        }
        if (tiles.length < 4) {
          final favCount = _favCount;
          tiles.add(_QuickGridTile(
            label: favCount == 0 ? 'Aún sin favoritas' : 'Favoritos',
            art: _TileArt.favorites,
            onTap: () {
              if (favCount == 0) {
                widget.onNavigate(1);
              } else {
                AppNavigator.openLibrary(AppNavigator.libraryFavorites);
              }
            },
          ));
        }
        // Conciertos, siempre a un toque (antes estaba dentro de «En vivo»).
        tiles.insert(
            tiles.isEmpty ? 0 : 1,
            _QuickGridTile(
              label: _concertBands > 0
                  ? 'Conciertos\n$_concertBands de tus bandas'
                  : 'Conciertos',
              art: _TileArt.concerts,
              onTap: () => context.router.openConcerts().then((band) {
                if (band != null && band.isNotEmpty) _listenBand(band);
              }),
            ));
        // Sin historial: 2 × 2.
        final shown = tiles.length >= 6 ? tiles.take(6).toList() : tiles.take(4).toList();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 175 / (56 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4)),
            children: shown,
          ),
        );
      },
    );
  }

  /// «Afinar Tu mix»: cada género se toca para sumarlo (+), tocar otra vez
  /// para quitarlo (−) y otra vez para dejarlo como estaba.
  Future<bool> _tuneMix() async {
    final hx = _hx(context);
    final add = (await hx.tuneGenres()).toSet();
    final out = (await hx.tuneOutGenres()).toSet();
    if (!mounted) return false;
    final names = hx.genreTitles;
    final ok = await showScrollSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Afinar Tu mix', style: context.type.oswald(AppType.title)),
                const SizedBox(height: 4),
                Text('Toca un género para sumarlo (+); otra vez para quitarlo (−).',
                    style: TextStyle(
                        color: context.palette.textDim, fontSize: AppType.label)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final n in names)
                    FilterChip(
                      showCheckmark: false,
                      avatar: add.contains(n)
                          ? Icon(Icons.add_rounded,
                              size: 18, color: context.palette.amber)
                          : out.contains(n)
                              ? Icon(Icons.remove_rounded,
                                  size: 18, color: context.palette.textDim)
                              : null,
                      label: Text(n,
                          style: TextStyle(
                              decoration: out.contains(n)
                                  ? TextDecoration.lineThrough
                                  : null)),
                      selected: add.contains(n),
                      onSelected: (_) => set(() {
                        if (add.contains(n)) {
                          add.remove(n);
                          out.add(n);
                        } else if (out.contains(n)) {
                          out.remove(n);
                        } else {
                          add.add(n);
                        }
                      }),
                    ),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  if (add.isNotEmpty || out.isNotEmpty)
                    TextButton(
                        onPressed: () => set(() {
                              add.clear();
                              out.clear();
                            }),
                        child: const Text('Quitar todo')),
                  const Spacer(),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Listo')),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return false;
    await hx.setTuneGenres(add.toList(), out.toList());
    if (!mounted) return true;
    final parts = [
      if (add.isNotEmpty) 'suma ${add.join(', ')}',
      if (out.isNotEmpty) 'sin ${out.join(', ')}',
    ];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        persist: false,
        content: Text(parts.isEmpty
            ? 'Tu mix vuelve a ser solo lo tuyo.'
            : 'Tu mix ahora ${parts.join(' y ')}.')));
    return true;
  }

  Widget _personalMix() {
    final r = context.look.r(AppRadius.xl);
    // De dónde sale: los 3 artistas que más pesan.
    final basis = ref.watch(mixBasisProvider).value ?? const <String>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(r),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _playMix,
          child: GlassSheen(
            radius: r,
            child: _GlassIf(
            on: context.look.glass,
            radius: r,
            hero: true,
            child: Container(
            constraints: const BoxConstraints(minHeight: 88),
            // Cristal: tarjeta translúcida; el color de la canción se ve
            // a través.
            decoration: context.look.glass
                ? null
                : BoxDecoration(
                    gradient: context.palette.heroGradient,
                    borderRadius: BorderRadius.circular(r),
                    border: Border.all(
                        color: context.look.minimal
                            ? context.palette.outline
                            : context.palette.borderAccent),
                  ),
            child: Stack(
              children: [
                // Decoración según el estilo: tolex y casete (Amplificador),
                // nada (Minimal) u ondas (Clásico).
                if (context.look.tolex)
                  const Positioned.fill(child: TolexTexture()),
                if (context.look.amp)
                  Positioned(
                    right: 92,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Opacity(
                        opacity: 0.45,
                        child: SizedBox(
                          width: 76,
                          height: 48,
                          child: CustomPaint(
                              painter: CassettePainter(context.palette.amber)),
                        ),
                      ),
                    ),
                  )
                else if (!context.look.minimal && !context.look.glass)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Opacity(
                      opacity: 0.35,
                      child: SizedBox(
                        width: 200,
                        height: 60,
                        child: CustomPaint(
                            painter: WavesPainter(context.palette.borderAccent)),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Franja compacta (antes ocupaba ¼ de pantalla).
                            // Con letra grande se achica en vez de cortarse.
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                  context.look.uppercaseTitles
                                      ? 'TU MIX · FAVORITOS Y LO ÚLTIMO'
                                      : 'Tu mix · favoritos y lo último',
                                  maxLines: 1,
                                  style: context.type.overlineOnAccent),
                            ),
                            const SizedBox(height: 4),
                            Text(
                                context.look.title(byModeOf(context, 
                                    'Suena como tú eres', 'Lo que más te suena')),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.type.oswald(22, height: 1.1)),
                            // De dónde sale: los 3 artistas que más pesan.
                            if (basis.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                    'Basado en lo que más escuchas: ${basis.length == 1 ? basis.first : '${basis.take(basis.length - 1).join(', ')} y ${basis.last}'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.overlineOnAccent
                                        .copyWith(letterSpacing: 0)),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Semantics(
                        button: true,
                        label: 'Reproducir tu mix',
                        child: Material(
                          color: Colors.white,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _playMixNow,
                            child: SizedBox(
                              width: 56,
                              height: 56,
                              child: _mixStarting
                                  ? const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Swatch.onLightInk),
                                    )
                                  : const Icon(Icons.play_arrow_rounded,
                                      size: 32, color: Swatch.onLightInk),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ),
          ),
        ),
      ),
    );
  }

  Widget _recentSection() {
    if (_loading) {
      return SizedBox(height: rowHeight(context, 200), child: const SkeletonRow());
    }
    if (_recent.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: glassFill(context, context.palette.surface),
            borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
            border: Border.all(color: glassEdge(context, context.palette.outline)),
          ),
          child: Row(
            children: [
              Icon(Icons.headphones_rounded, color: context.palette.amber, size: 30),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Aún no has escuchado nada. Busca una canción y empieza el ruido.',
                  style: TextStyle(color: context.palette.textDim, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: rowHeight(context, 200),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _recentNotPlaying.length,
        separatorBuilder: (context, i) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final rec = _recentNotPlaying;
          final s = rec[i];
          return FadeIn(
            order: i,
            child: _RecentCard(
              song: s,
              onTap: () => playSongs(context, rec, i, source: 'Seguir escuchando'),
            ),
          );
        },
      ),
    );
  }

  Widget _stopNotice() {
    return ValueListenableBuilder<String?>(
      valueListenable: _hx(context).lastStop,
      builder: (context, v, _) {
        if (v == null || !v.contains('|')) return const SizedBox.shrink();
        final i = v.indexOf('|');
        final hora = v.substring(0, i);
        final motivo = v.substring(i + 1);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            decoration: BoxDecoration(
              color: context.palette.amberTint,
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              border:
                  Border.all(color: context.palette.amberLine),
            ),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('La música se detuvo a las $hora',
                        style: TextStyle(
                            color: context.palette.amber,
                            fontWeight: FontWeight.w800,
                            fontSize: AppType.label)),
                    const SizedBox(height: 2),
                    Text(motivo,
                        style: const TextStyle(fontSize: AppType.label, height: 1.3)),
                  ],
                ),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  tooltip: 'Cerrar aviso',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: _hx(context).clearStops,
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// Recordatorio de la copia de seguridad (cada 30 días).
  /// Oculta [child] mientras se muestra el aviso de música cortada.
  Widget _quietWhenStop(Widget child) => ValueListenableBuilder<String?>(
        valueListenable: _hx(context).lastStop,
        builder: (context, v, _) =>
            v != null && v.contains('|') ? const SizedBox.shrink() : child,
      );

  Widget _backupNotice() {
    // Se recalcula al hacer una copia (BackupService.done).
    return ValueListenableBuilder<int>(
      valueListenable: _hx(context).backupDone,
      builder: (context, _, __) => _backupNoticeInner(),
    );
  }
}

/// Primera canción con carátula (o null).
Song? _firstWithImage(List<Song> songs) {
  for (final s in songs) {
    if (s.image.isNotEmpty) return s;
  }
  return null;
}

/// Hasta 4 artistas distintos, para el mosaico de una lista sin carátulas.
List<String> _firstArtists(List<Song> songs) {
  final out = <String>[];
  final seen = <String>{};
  for (final s in songs) {
    final a = s.artist.trim();
    if (a.isEmpty || !seen.add(a.toLowerCase())) continue;
    out.add(a);
    if (out.length == 4) break;
  }
  return out;
}
