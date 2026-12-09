part of '../home_screen.dart';

/// Filas del inicio: descubrir, escena local, lanzamientos, emergentes y mixes.
extension _HomeRows on _HomeTabState {
  Widget _discoverChips() {
    final labels = [
      MusicModeService.profile.newArtists,
      'Lanzamientos',
      'Hecho en Colombia',
    ];
    return Dense(child: SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: labels.length,
        separatorBuilder: (context, i) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final on = _disc == i;
          return Semantics(
            button: true,
            selected: on,
            child: GestureDetector(
            onTap: () {
              if (!on) HapticFeedback.selectionClick();
              if (_disc == 1 && i != 1) _leaveReleases();
              _rebuild(() => _disc = i);
            },
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.fast),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? AppColors.redBtn : AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: on ? null : Border.all(color: AppColors.outline),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(labels[i],
                    style: TextStyle(
                        fontSize: AppType.label,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : AppColors.textDim)),
                // Punto: hay lanzamientos nuevos de tus artistas.
                if (i == 1)
                  ValueListenableBuilder<int>(
                    valueListenable: ReleaseWatch.fresh,
                    builder: (_, n, __) => n == 0
                        ? const SizedBox.shrink()
                        : Semantics(
                            label: n == 1
                                ? 'Hay un lanzamiento nuevo'
                                : 'Hay $n lanzamientos nuevos',
                            child: Container(
                            margin: const EdgeInsets.only(left: 6),
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: AppColors.amber, shape: BoxShape.circle),
                          )),
                  ),
              ]),
            ),
          ));
        },
      ),
    ));
  }

  /// «Hecho en Colombia»: la escena local, con filtros de ciudad (rock) o
  /// de género (Pulso).
  Widget _localScene() {
    final mixes = LocalScene.mixes(_sceneFilter);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Un solo botón con menú (antes una segunda fila de chips).
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: PopupMenuButton<String>(
            tooltip: 'Filtrar',
            initialValue: _sceneFilter,
            onSelected: (f) => _rebuild(() => _sceneFilter = f),
            itemBuilder: (_) => [
              for (final f in LocalScene.filters)
                CheckedPopupMenuItem(
                    value: f, checked: _sceneFilter == f, child: Text(f)),
            ],
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.filter_list_rounded,
                    size: 18, color: AppColors.textDim),
                const SizedBox(width: 6),
                Text(_sceneFilter == 'Todo' ? 'Filtrar: todo' : 'Filtrar: $_sceneFilter',
                    style: TextStyle(
                        color: AppColors.textDim,
                        fontWeight: FontWeight.w600)),
                Icon(Icons.expand_more_rounded,
                    size: 18, color: AppColors.textDim),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: rowHeight(context, 176),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: mixes.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final m = mixes[i];
            return _MixCard(
              def: m,
              onTap: () => _openMix(m.title, m.subtitle, m.colors,
                  MixService.buildMix(m.artists, pick: 50, perArtist: 5)),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
    ]);
  }

  Widget _backupNoticeInner() {
    if (_backupSeen != BackupService.done.value) {
      _backupSeen = BackupService.done.value;
      _backupDue = BackupService.shouldRemind();
    }
    return FutureBuilder<bool>(
      future: _backupDue,
      builder: (context, snap) {
        if (snap.data != true) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
              border: Border.all(color: AppColors.outline),
            ),
            child: Row(children: [
              Icon(Icons.backup_rounded, color: AppColors.amber),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                    'Haz una copia de seguridad para no perder tus favoritas y listas.',
                    style: TextStyle(fontSize: AppType.label, height: 1.3)),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    await BackupService.export();
                  } catch (e) { AppLog.w('home_screen', e); }
                },
                child: const Text('Hacer copia'),
              ),
              IconButton(
                tooltip: 'Más tarde',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  BackupService.snooze();
                  _rebuild(() => _backupDue = Future.value(false));
                },
              ),
            ]),
          ),
        );
      },
    );
  }

  /// Historial sin la canción que está sonando (ya se ve abajo).
  List<Song> get _recentNotPlaying {
    final cur = PlaybackUi.instance.song.value;
    if (cur == null) return _recent;
    return [
      for (final s in _recent)
        if (!(s.title == cur.title && s.artist == cur.artist)) s
    ];
  }

  Widget _releasesRow() {
    _releasesFuture ??= _loadReleases();
    return SizedBox(
      height: rowHeight(context, 214),
      child: FutureBuilder<List<ReleaseItem>>(
        future: _releasesFuture,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonRow();
          }
          final list = snap.data ?? const <ReleaseItem>[];
          if (list.isEmpty) {
            return Align(
              alignment: Alignment.topCenter,
              child: StateMessage(
                compact: true,
                icon: Icons.album_outlined,
                title: 'Sin lanzamientos recientes',
                message: 'No encontré discos nuevos de tus artistas.',
                actionLabel: 'Reintentar',
                onAction: () => _rebuild(() => _releasesFuture = null),
              ),
            );
          }
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final r = list[i];
              // InkWell: el lector de pantalla lo anuncia como botón.
              return InkWell(
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SongListScreen(
                      title: r.album.title,
                      subtitle: r.artist,
                      stream: ArtistInfoService.instance
                          .albumTracks(r.album, r.artist)
                          .asStream(),
                      emptyMessage: 'No pude cargar este disco.',
                    ),
                  ),
                ),
                child: SizedBox(
                  width: 140,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(children: [
                        CoverArt(
                            url: r.album.cover,
                            size: 140,
                            radius: 12,
                            seed: r.artist),
                        if (ReleaseWatch.isNew(r.album.id))
                          Positioned(
                            left: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.redBtn,
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                              ),
                              child: const Text('NUEVO',
                                  style: TextStyle(
                                      fontSize: AppType.caption,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white)),
                            ),
                          ),
                      ]),
                      const SizedBox(height: 8),
                      Text(r.album.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: AppType.label)),
                      Text(r.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.textDim, fontSize: AppType.caption)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _emergingRow() {
    _emergingFuture ??= _loadEmerging();
    return SizedBox(
      height: rowHeight(context, 150),
      child: FutureBuilder<List<ArtistInfo>>(
        future: _emergingFuture,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SkeletonRow(
                itemWidth: 96, coverHeight: 88, circle: true);
          }
          final list = snap.data ?? const <ArtistInfo>[];
          if (list.isEmpty) {
            return Align(
              alignment: Alignment.topCenter,
              child: StateMessage(
                compact: true,
                icon: Icons.cloud_off_rounded,
                title: 'No pude cargar ${MusicModeService.profile.artists}',
                message: 'Revisa tu conexión.',
                actionLabel: 'Reintentar',
                isError: true,
                onAction: () => _rebuild(() => _emergingFuture = null),
              ),
            );
          }
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, i) {
              final a = list[i];
              return InkWell(
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => ArtistScreen(name: a.name))),
                child: SizedBox(
                  width: 96,
                  child: Column(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 88,
                          height: 88,
                          child: a.picture.isEmpty
                              ? ColoredBox(color: AppColors.surfaceWarm)
                              // Decodificada al tamaño del círculo, no a la
                              // resolución original de la foto.
                              : Image.network(a.picture,
                                  fit: BoxFit.cover,
                                  cacheWidth: (88 * MediaQuery.devicePixelRatioOf(context)).round()),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(a.name,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: AppType.caption, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// El ▶ redondo: arma Tu mix y suena directo (la tarjeta abre la lista).
  Future<void> _playMixNow() async {
    if (_mixStarting) return;
    // Se ve cargando desde el primer toque (también mientras revisa el
    // internet) y no se puede tocar dos veces.
    _rebuild(() => _mixStarting = true);
    unawaited(HapticFeedback.mediumImpact());
    final artists = await MixService.tunedArtists();
    if (!mounted) return;
    // Sin internet: Tu mix sale de tus MP3 y descargadas.
    if (!await MixService.online()) {
      if (!mounted) return;
      _rebuild(() => _mixStarting = false);
      _offlineMix(artists);
      return;
    }
    if (!mounted) return;
    if (artists.isEmpty) {
      _rebuild(() => _mixStarting = false);
      unawaited(_playMix());
      return;
    }
    try {
      final first = await MixService.buildMix(artists, pick: 30, perArtist: 10)
          .firstWhere((l) => l.isNotEmpty)
          .timeout(const Duration(seconds: 25));
      if (!mounted) return;
      playSongs(context, first, 0, source: 'Tu mix');
    } catch (_) {
      // Internet muy lento: se arma con lo que hay en el teléfono.
      if (mounted) _offlineMix(artists, slow: true);
    } finally {
      if (mounted) _rebuild(() => _mixStarting = false);
    }
  }

  /// Tu mix con lo que hay en el teléfono (cuando no hay internet).
  void _offlineMix(List<String> artists, {bool slow = false}) {
    final l = MixService.offlineMix(artists);
    if (l.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          persist: false,
          content: Text(
              'Sin internet y sin canciones guardadas. Agrega MP3 o descarga canciones para escuchar sin conexión.')));
      return;
    }
    playSongs(context, l, 0, source: 'Tu mix sin internet');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        persist: false,
        content: Text(slow
            ? 'El internet está muy lento: Tu mix suena con tus MP3 y descargadas.'
            : 'Sin internet: Tu mix suena con tus MP3 y descargadas.')));
  }
}
