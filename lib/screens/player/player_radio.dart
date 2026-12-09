part of '../player_screen.dart';

extension _PlayerRadio on _PlayerScreenState {
  Future<void> _showHeard(String station) async {
    final l = await RadioNow.history(station);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: l.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                    'Esta emisora todavía no ha dicho qué canciones suenan (no todas lo envían).',
                    style: TextStyle(color: AppColors.textDim)),
              )
            : ListView(shrinkWrap: true, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text('Sonó en $station',
                      style: const TextStyle(
                          fontSize: AppType.title, fontWeight: FontWeight.w800)),
                ),
                // Radio a la carta: el estilo de la emisora, sin anuncios.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.pop(c);
                        _radioDna(station);
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: const Text('Mix con su estilo'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(c);
                        _dnaCard(station);
                      },
                      icon: const Icon(Icons.fingerprint_rounded, size: 18),
                      label: const Text('Tarjeta ADN'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(c);
                        final songs = await RadioNow.missedToday(station);
                        if (!mounted) return;
                        if (songs.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text('Hoy todavía no registré canciones de esta emisora.')));
                          return;
                        }
                        nowSource.value = 'Lo que sonó hoy en $station';
                        await PlaybackService.instance.playQueue(songs, 0);
                      },
                      icon: const Icon(Icons.history_rounded, size: 18),
                      label: const Text('Lo que me perdí hoy'),
                    ),
                  ]),
                ),
                for (final e in l)
                  ListTile(
                    title: Text(e.$1, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${e.$2.hour.toString().padLeft(2, '0')}:${e.$2.minute.toString().padLeft(2, '0')}',
                        style: TextStyle(color: AppColors.textDim)),
                    trailing: IconButton(
                      tooltip: 'Guardar en favoritas',
                      icon: const Icon(Icons.favorite_border_rounded),
                      onPressed: () async {
                        final m = ScaffoldMessenger.of(context);
                        final sv = await RadioNow.save(e.$1);
                        m.showSnackBar(SnackBar(
                            content: Text(sv == null
                                ? 'No la encontré para guardarla.'
                                : 'Guardada: ${sv.title}')));
                      },
                    ),
                  ),
              ]),
      ),
    );
  }

  /// «Radio a la carta»: mix con los artistas que más pone la emisora y los
  /// que también te gustan (sin anuncios, a tu ritmo).
  /// Tarjeta para compartir: el «ADN» musical de la emisora.
  Future<void> _dnaCard(String station) async {
    final mine = await MixService.personalArtists();
    final artists = await RadioNow.dnaArtists(station, mine: mine);
    if (!mounted) return;
    if (artists.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Escucha un poco más esta emisora para armar su ADN.')));
      return;
    }
    final mineK = {for (final m in mine) m.toLowerCase()};
    final common = artists.where((a) => mineK.contains(a.toLowerCase())).length;
    await showCardShare(context,
        kicker: 'ADN DE EMISORA',
        title: station,
        lines: [
          for (var i = 0; i < artists.length && i < 8; i++) '${i + 1}. ${artists[i]}',
          if (common > 0) 'En común contigo: $common artistas',
        ],
        text: 'El ADN de $station según RockPlay IA: ${artists.take(8).join(', ')}');
  }

  Future<void> _radioDna(String station) async {
    final m = ScaffoldMessenger.of(context);
    final mine = await MixService.personalArtists();
    final artists = await RadioNow.dnaArtists(station, mine: mine);
    if (artists.length < 3) {
      m.showSnackBar(const SnackBar(
          content: Text('Escucha un poco más esta emisora: necesito al menos 3 artistas para conocer su estilo.')));
      return;
    }
    m.showSnackBar(SnackBar(content: Text('Armando un mix con el estilo de $station…')));
    // Además de lo que pone la emisora, artistas parecidos según Deezer
    // (para descubrir, no solo repetir).
    final extra = <String>[];
    try {
      final rel = await Future.wait([
        for (final a in artists.take(4))
          ArtistInfoService.instance.relatedNames(a, limit: 2)
      ]).timeout(const Duration(seconds: 8));
      final have = {for (final a in artists) a.toLowerCase()};
      for (final l in rel) {
        for (final n in l) {
          if (have.add(n.toLowerCase())) extra.add(n);
        }
      }
    } catch (e) { AppLog.w('player_radio', e); }
    final songs = await MixService.buildMix([...artists, ...extra], pick: 30, perArtist: 3).last;
    if (songs.isEmpty) return;
    nowSource.value = 'Radio a la carta · $station';
    await PlaybackService.instance.playQueue(songs, 0);
  }

  Widget _liveBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 4),
      child: Column(
        children: [
          // «¿Qué está sonando?»: lo que envía la emisora.
          ValueListenableBuilder<(String, String)?>(
            valueListenable: RadioNow.song,
            builder: (context, p, _) {
              final station = pb.song.value?.title ?? '';
              final now = p == null ? '' : '${p.$1} - ${p.$2}';
              return Column(children: [
                if (p != null) ...[
                  Text('AHORA SUENA',
                      style: AppType.overline.copyWith(color: AppColors.amber)),
                  const SizedBox(height: 4),
                  // Canción arriba, artista abajo y los 2 íconos en su propia
                  // fila: antes los íconos le quitaban espacio y se cortaba.
                  Text(p.$2,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(p.$1,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppType.body, color: AppColors.textDim)),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                      tooltip: 'Guardar en favoritas',
                      icon: Icon(Icons.favorite_border_rounded,
                          color: AppColors.textDim),
                      onPressed: () async {
                        final m = ScaffoldMessenger.of(context);
                        final sv = await RadioNow.save(now);
                        m.showSnackBar(SnackBar(
                            persist: false,
                            content: Text(sv == null
                                ? 'No la encontré para guardarla.'
                                : 'Guardada en favoritas: ${sv.title}')));
                      },
                    ),
                    IconButton(
                      // Lupa: lleva a Buscar (no se confunde con el play).
                      tooltip: 'Buscar la canción completa',
                      icon: Icon(Icons.manage_search_rounded,
                          color: AppColors.textDim),
                      onPressed: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        mainTabWant.value = 1;
                        searchHubWantMode.value = 0;
                        searchWantQuery.value = '${p.$1} ${p.$2}';
                      },
                    ),
                  ]),
                ] else ...[
                  Text('Esta emisora no dice qué canción suena.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: AppType.label, color: AppColors.textFaint)),
                ],
                const SizedBox(height: 4),
                Wrap(alignment: WrapAlignment.center, children: [
                  // Aunque la emisora diga el nombre, a veces se equivoca o
                  // manda publicidad: reconocer siempre está a mano.
                  TextButton.icon(
                      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                      icon: const Icon(Icons.hearing_rounded, size: 18),
                      label: const Text('¿Qué canción es?'),
                      onPressed: () async {
                        final q = await showRecognizeSheet(context,
                            streamUrl: pb.song.value?.url ?? '');
                        // «Buscar y escuchar»: lleva la canción a Buscar.
                        if (q == null || !context.mounted) return;
                        Navigator.of(context).popUntil((r) => r.isFirst);
                        mainTabWant.value = 1;
                        searchHubWantMode.value = 0;
                        searchWantQuery.value = q;
                      },
                    ),
                  TextButton.icon(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text('Lo que sonó'),
                    onPressed: () => _showHeard(station),
                  ),
                  ValueListenableBuilder<List<Song>?>(
                    valueListenable: SongQueueMemory.queue,
                    builder: (context, q, _) => q == null || q.isEmpty
                        ? const SizedBox.shrink()
                        : TextButton.icon(
                            style: TextButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                foregroundColor: AppColors.amber),
                            onPressed: SongQueueMemory.resume,
                            icon: const Icon(Icons.undo_rounded, size: 18),
                            label: Text('Volver a tu cola · ${q.length}'),
                          ),
                  ),
                ]),
              ]);
            },
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- radio
  Widget _radioContent(BuildContext context, Song song) {
    return Column(
      children: [
        _topBar(context),
        Expanded(
          child: _pullToClose(SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 12),
                // Deslizar la placa cambia a otra emisora guardada.
                _swipeable(_stationPlate(song)),
                _errorBanner(),
                _liveBar(),
              ],
            ),
          )),
        ),
        _radioControls(),
        const SizedBox(height: 12),
      ],
    );
  }

  /// Placa de la emisora: logo nítido (no ampliado) y «● EN VIVO».
  Widget _stationPlate(Song song) {
    final st = RadioStation(
        id: song.query, name: song.title, url: '', favicon: song.image);
    // Con letra grande la placa se achica para que todo quepa.
    final big = MediaQuery.textScalerOf(context).scale(10) > 12;
    return Container(
      width: big ? 240 : 300,
      padding: EdgeInsets.symmetric(vertical: big ? 18 : 28, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.xl)),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        children: [
          StationLogo(station: st, size: 120, radius: AppLook.r(AppRadius.lg)),
          const SizedBox(height: 16),
          Text(
            AppLook.title(song.title),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.oswald(26, height: 1.1),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.redBtn,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _PulseDot(color: Colors.white, size: 7),
              const SizedBox(width: 6),
              const Text('EN VIVO',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: AppType.caption,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5)),
            ]),
          ),
        ],
      ),
    );
  }

  /// Radio: solo lo que funciona (otra emisora · parar/sonar · dormir).
  Widget _radioControls() {
    return ListenableBuilder(
      listenable: Listenable.merge([pb.playing, pb.loading, pb.sleepLabel]),
      builder: (context, _) {
        final svc = PlaybackService.instance;
        final loading = pb.loading.value;
        final playing = pb.playing.value;
        Widget side(IconData i, String label, VoidCallback onTap,
                {bool on = false}) =>
            SizedBox(
              width: 96,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(i,
                        size: 26,
                        color: on ? AppColors.amber : AppColors.textDim),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: AppType.caption,
                              color: on ? AppColors.amber : AppColors.textDim)),
                    ),
                  ]),
                ),
              ),
            );
        return Column(children: [
          if (loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Conectando con la emisora…',
                  style: TextStyle(
                      fontSize: AppType.caption, color: AppColors.textFaint)),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              side(Icons.radio_rounded, 'Otra emisora', () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                mainTabWant.value = 1;
                searchHubWantMode.value = 2;
              }),
              Semantics(
                button: true,
                label: playing ? 'Detener' : 'Escuchar',
                child: SizedBox(
                  width: 76,
                  height: 76,
                  child: Stack(alignment: Alignment.center, children: [
                    if (loading)
                      const SizedBox(
                        width: 76,
                        height: 76,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    Material(
                      color: AppColors.redBtn,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          playing ? svc.pause() : svc.play();
                        },
                        child: SizedBox(
                          width: loading ? 66 : 76,
                          height: loading ? 66 : 76,
                          child: Icon(
                              playing
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                              size: 40,
                              color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              side(
                  Icons.bedtime_outlined,
                  pb.sleepLabel.value ?? 'Dormir',
                  _sleepSheet,
                  on: pb.sleepLabel.value != null),
            ],
          ),
        ]);
      },
    );
  }
}
