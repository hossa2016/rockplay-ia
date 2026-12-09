part of '../home_screen.dart';

extension _HomeSections on _HomeTabState {
  Future<List<MixDef>> _buildDaily() async {
    var arts = <String>[];
    try {
      arts = await MixService.personalArtists();
    } catch (e) { AppLog.w('home_sections', e); }
    final uniq = <String>[];
    final seen = <String>{};
    for (final a in arts) {
      if (seen.add(a.toLowerCase())) uniq.add(a);
    }
    // Pocos datos: se completa con artistas de arranque del modo hasta 6.
    final mine = uniq.length;
    if (uniq.length < 6) {
      for (final a in MixService.modeSeeds) {
        if (uniq.length >= 6) break;
        if (seen.add(a.toLowerCase())) uniq.add(a);
      }
    }
    // Si dominan los de arranque, se dice con honestidad.
    final starter = mine * 2 < uniq.length;
    final d = DateTime.now().subtract(const Duration(hours: 5));
    final seed = d.year * 400 + d.month * 32 + d.day;
    uniq.shuffle(math.Random(seed));
    final n = uniq.length >= 12 ? 4 : (uniq.length >= 8 ? 3 : 2);
    // Reparto parejo (sin mínimo de 3: con 6 artistas, 3 y 3).
    final per = (uniq.length / n).ceil().clamp(1, 10).toInt();
    final groups = [
      for (var i = 0; i < n; i++)
        if (uniq.skip(i * per).isNotEmpty) uniq.skip(i * per).take(per).toList()
    ];
    // Descubrimiento: el Mix diario 1 es «lo de siempre»; los demás suman 3
    // artistas parecidos (Deezer) que no escuchas. Antes los cuatro salían
    // de los mismos artistas tuyos.
    final extra = await Future.wait([
      for (var i = 0; i < groups.length; i++)
        i == 0 || starter
            ? Future.value(const <String>[])
            : _related(groups[i], seen, seed + i),
    ]);
    return [
      for (var i = 0; i < groups.length; i++)
        MixDef(
          'Mix diario ${i + 1}',
          starter
              ? 'Para empezar · se ajusta a lo que escuches'
              : extra[i].isEmpty
                  ? _HomeTabState._names(groups[i])
                  : '${_HomeTabState._names(groups[i].take(2).toList())} y parecidos',
          const [Icons.today_rounded, Icons.bolt_rounded, Icons.album_rounded, Icons.graphic_eq_rounded][i % 4],
          AppPalettes.cards[i % AppPalettes.cards.length],
          [...groups[i], ...extra[i]],
        ),
    ];
  }

  /// Hasta 3 artistas parecidos a los de [group] que no están en [mine].
  Future<List<String>> _related(
      List<String> group, Set<String> mine, int seed) async {
    // Mismos parecidos todo el día (antes cambiaban al refrescar).
    final ck = '$seed|${group.first}';
    final hit = _HomeTabState._relatedCache[ck];
    if (hit != null) return hit;
    try {
      final r = await DeezerService()
          .similarOnly(group.first)
          .timeout(const Duration(seconds: 6));
      if (r == null) return const <String>[];
      final bl = BlockService.instance;
      final out = <String>[];
      final mineK = {for (final m in mine) TextNorm.key(m)};
      for (final a in r.similar.toList()..shuffle(math.Random(seed))) {
        if (mineK.contains(TextNorm.key(a)) || bl.isBlockedAuthor(a)) continue;
        out.add(a);
        if (out.length == 3) break;
      }
      return _HomeTabState._relatedCache[ck] = out;
    } catch (_) {
      return const <String>[];
    }
  }

  Widget _dailyRow() {
    // Se renuevan solos al cambiar el día (a las 5 a. m.).
    final day = DateTime.now().subtract(const Duration(hours: 5)).day;
    if (day != _dailyDay) {
      _dailyDay = day;
      _dailyFuture = null;
    }
    _dailyFuture ??= _loadDaily();
    return FutureBuilder<List<MixDef>>(
      future: _dailyFuture,
      builder: (context, snap) {
        final l = snap.data ?? const <MixDef>[];
        if (snap.connectionState != ConnectionState.done) {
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
                    MixService.buildMix(m.artists, pick: 40, perArtist: 6)),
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
      valueListenable: RadioService.instance.lastChanged,
      builder: (context, v, _) {
        if (_lastRadioSeen != v) {
          _lastRadioSeen = v;
          _lastRadio = RadioService.instance.last();
        }
        // …y cuando pones a sonar otra lista o mix.
        return ValueListenableBuilder<List<RecentSource>>(
          valueListenable: RecentSources.instance.items,
          builder: (context, _, __) => _quickInner(),
        );
      },
    );
  }

  Widget _quickInner() {
    return FutureBuilder<RadioStation?>(
      future: _lastRadio,
      builder: (context, snap) {
        if (_loading) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _QuickSkeleton(),
          );
        }
        final st = snap.data;
        final hour = _hourMixes().first;
        // La canción que suena ya está en el mini reproductor: no se repite.
        final rec = _recentNotPlaying;
        // «Lo último que pusiste»: listas, mixes, álbumes, tus MP3 y la
        // emisora. Nada de lo que ya sale más abajo en Inicio.
        final recents = [
          for (final r in RecentSources.instance.items.value)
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
                final dl = DownloadService.instance;
                // Se arman de nuevo (no la lista vieja guardada).
                if (r.title == 'Mis MP3' || r.title == 'Descargadas') {
                  final all = [
                    for (final o in dl.itemsOf(mp3: r.title == 'Mis MP3')) o.song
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
                MixService.buildMix(MixService.pool(hour),
                    pick: 70, perArtist: 4, keepOrder: true)),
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
          tiles.add(_QuickGridTile(
            label: _favCount == 0 ? 'Aún sin favoritas' : 'Favoritos',
            art: _TileArt.favorites,
            onTap: () {
              if (_favCount == 0) {
                widget.onNavigate(1);
              } else {
                widget.onNavigate(2);
                libraryWantTab.value = 0;
              }
            },
          ));
        }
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
    final add = (await MixService.tuneGenres()).toSet();
    final out = (await MixService.tuneOutGenres()).toSet();
    if (!mounted) return false;
    final names = [for (final g in MixService.genre) g.title];
    final ok = await showModalBottomSheet<bool>(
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
                Text('Afinar Tu mix', style: AppType.oswald(AppType.title)),
                const SizedBox(height: 4),
                Text('Toca un género para sumarlo (+); otra vez para quitarlo (−).',
                    style: TextStyle(
                        color: AppColors.textDim, fontSize: AppType.label)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final n in names)
                    FilterChip(
                      showCheckmark: false,
                      avatar: add.contains(n)
                          ? Icon(Icons.add_rounded,
                              size: 18, color: AppColors.amber)
                          : out.contains(n)
                              ? Icon(Icons.remove_rounded,
                                  size: 18, color: AppColors.textDim)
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
    await MixService.setTuneGenres(add.toList(), out.toList());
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
    final r = AppLook.r(AppRadius.xl);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(r),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _playMix,
          child: Container(
            constraints: const BoxConstraints(minHeight: 88),
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(r),
              border: Border.all(
                  color: AppLook.minimal
                      ? AppColors.outline
                      : AppColors.borderAccent),
            ),
            child: Stack(
              children: [
                // Decoración según el estilo: tolex y casete (Amplificador),
                // nada (Minimal) u ondas (Clásico).
                if (AppLook.tolex)
                  const Positioned.fill(child: TolexTexture()),
                if (AppLook.amp)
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
                              painter: CassettePainter(AppColors.amber)),
                        ),
                      ),
                    ),
                  )
                else if (!AppLook.minimal)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Opacity(
                      opacity: 0.35,
                      child: SizedBox(
                        width: 200,
                        height: 60,
                        child: CustomPaint(
                            painter: WavesPainter(AppColors.borderAccent)),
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
                                  AppLook.uppercaseTitles
                                      ? 'TU MIX · FAVORITOS Y LO ÚLTIMO'
                                      : 'Tu mix · favoritos y lo último',
                                  maxLines: 1,
                                  style: AppType.overlineOnAccent),
                            ),
                            const SizedBox(height: 4),
                            Text(
                                AppLook.title(byMode(
                                    'Suena como tú eres', 'Lo que más te suena')),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.oswald(22, height: 1.1)),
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
                                          color: Color(0xFF111118)),
                                    )
                                  : const Icon(Icons.play_arrow_rounded,
                                      size: 32, color: Color(0xFF111118)),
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
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              Icon(Icons.headphones_rounded, color: AppColors.amber, size: 30),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Aún no has escuchado nada. Busca una canción y empieza el ruido.',
                  style: TextStyle(color: AppColors.textDim, height: 1.4),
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
      valueListenable: StopLog.last,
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
              color: AppColors.amberTint,
              borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
              border:
                  Border.all(color: AppColors.amberLine),
            ),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('La música se detuvo a las $hora',
                        style: TextStyle(
                            color: AppColors.amber,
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
                  onPressed: StopLog.clear,
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  /// Recordatorio de la copia de seguridad (cada 30 días).
  Widget _backupNotice() {
    // Se recalcula al hacer una copia (BackupService.done).
    return ValueListenableBuilder<int>(
      valueListenable: BackupService.done,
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
