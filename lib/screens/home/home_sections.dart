part of '../home_screen.dart';

extension _HomeSections on _HomeTabState {
  Future<List<MixDef>> _buildDaily() async {
    var arts = <String>[];
    try {
      arts = await MixService.personalArtists();
    } catch (_) {}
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
    return [
      for (var i = 0; i < n; i++)
        if (uniq.skip(i * per).isNotEmpty)
          MixDef(
            'Mix diario ${i + 1}',
            starter
                ? 'Para empezar · se ajusta a lo que escuches'
                : _HomeTabState._names(uniq.skip(i * per).take(per).toList()),
            const [Icons.today_rounded, Icons.bolt_rounded, Icons.album_rounded, Icons.graphic_eq_rounded][i % 4],
            AppPalettes.cards[i % AppPalettes.cards.length],
            uniq.skip(i * per).take(per).toList(),
          ),
    ];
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
        return _quickInner();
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
        final daily = _dailyCache;
        final hour = _hourMixes().first;
        // La canción que suena ya está en el mini reproductor: no se repite.
        final rec = _recentNotPlaying;
        final tiles = <Widget>[
          // «Tu mix» ya es la tarjeta grande de abajo: aquí, Lanzamientos.
          _QuickGridTile(
            // Palabra corta: «Lanzamientos» se partía («Lanzamie/ntos»).
            label: 'Lo nuevo',
            art: _TileArt.releases,
            onTap: _openReleases,
          ),
          _QuickGridTile(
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
          ),
          if (daily.isNotEmpty)
            _QuickGridTile(
              label: daily.first.title,
              colors: daily.first.colors,
              artists: daily.first.artists,
              onTap: () => _openMix(daily.first.title, daily.first.subtitle,
                  daily.first.colors,
                  MixService.buildMix(daily.first.artists,
                      pick: 40, perArtist: 6)),
            ),
          _QuickGridTile(
            label: hour.title,
            colors: hour.colors,
            artists: hour.artists,
            onTap: () => _openMix(hour.title, hour.subtitle, hour.colors,
                MixService.buildMix(MixService.pool(hour),
                    pick: 70, perArtist: 4, keepOrder: true)),
          ),
          if (rec.isNotEmpty)
            _QuickGridTile(
              label: rec.first.title,
              song: rec.first,
              onTap: () => playSongs(context, rec, 0,
                  source: 'Seguir escuchando'),
            ),
          if (st != null)
            _QuickGridTile(
              label: _tileStationName(st.shortName),
              station: st,
              onTap: () => playStation(context, st),
            )
          else if (rec.length > 1)
            _QuickGridTile(
              label: rec[1].title,
              song: rec[1],
              onTap: () => playSongs(context, rec, 1,
                  source: 'Seguir escuchando'),
            ),
        ];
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
                            Text(
                                AppLook.uppercaseTitles
                                    ? 'TU MIX · FAVORITOS Y LO ÚLTIMO'
                                    : 'Tu mix · favoritos y lo último',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.overlineOnAccent),
                            const SizedBox(height: 4),
                            Text(
                                AppLook.title(byMode(
                                    'Suena como tú eres', 'Lo que más te suena')),
                                maxLines: 1,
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
