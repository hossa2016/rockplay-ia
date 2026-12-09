part of '../home_screen.dart';

extension _HomeDiscover on _HomeTabState {
  Widget _discoverBody() {
    switch (_disc) {
      case 0:
        return _emergingRow();
      case 1:
        return _releasesRow();
      default:
        return _localScene();
    }
  }

  Future<List<ReleaseItem>> _loadReleases() async {
    var names = <String>[];
    try {
      names = await MixService.personalArtists();
    } catch (e) { AppLog.w('home_discover', e); }
    names = names.toSet().take(12).toList();
    await ReleaseWatch.ensureLoaded();
    final l = await ArtistInfoService.instance.recentReleases(names);
    // Lo nuevo primero; se marca como visto al salir de Lanzamientos.
    l.sort((a, b) => (ReleaseWatch.isNew(b.album.id) ? 1 : 0) -
        (ReleaseWatch.isNew(a.album.id) ? 1 : 0));
    _relIds = [for (final r in l) r.album.id];
    return l;
  }

  void _leaveReleases() {
    if (_relIds.isNotEmpty) ReleaseWatch.markSeen(_relIds);
  }

  Future<List<ArtistInfo>> _loadEmerging() async {
    var seeds = <String>[];
    try {
      seeds = await MixService.personalArtists();
    } catch (e) { AppLog.w('home_discover', e); }
    if (MusicModeService.general) {
      // Cuota de variedad: como máximo la mitad de las semillas son tuyas;
      // el resto sale de tus géneros favoritos o de las semillas del modo.
      final own = (seeds.toSet().toList()..shuffle()).take(3).toList();
      final other = <String>[
        // El rock no cuenta como «otro género» en Pulso: ya lo tienes.
        for (final g in PulsoPrefs.favGenres.value)
          if (g != 'Rock') ...(_HomeTabState._genreSeeds[g] ?? const <String>[]),
        ...MixService.modeSeeds,
      ]..shuffle();
      final keys = own.map(SongMeta.artistKey).toSet();
      seeds = [...own];
      for (final o in other) {
        if (seeds.length >= 6) break;
        if (keys.add(SongMeta.artistKey(o))) seeds.add(o);
      }
    } else {
      if (seeds.length < 3) {
        seeds = [
          ...seeds,
          'Nirvana', 'Foo Fighters', 'Soda Stereo', 'Pearl Jam', 'Green Day', 'Metallica',
        ];
      }
      seeds = (seeds.toSet().toList()..shuffle()).take(6).toList();
    }
    // Tope de 2 artistas nuevos por género: las semillas del mismo género
    // comparten cupo.
    final groupOf = <String, String>{
      for (final e in _HomeTabState._genreSeeds.entries)
        for (final a in e.value) a: e.key,
    };
    return ArtistInfoService.instance.emerging(seeds, groupOf: groupOf);
  }

  /// «Escuchar banda» desde Conciertos: la busca en la pestaña Buscar.
  void _listenBand(String band) {
    widget.onNavigate(1);
    searchHubWantMode.value = 0;
    searchWantQuery.value = band;
  }

  void _openMix(String title, String subtitle, List<Color> colors,
      Stream<List<Song>> stream) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SongListScreen(
        // Afinar vive dentro de Tu mix (antes en la tarjeta de Inicio).
        onTune: title == 'Tu mix'
            ? () async {
                if (await _tuneMix() && mounted) {
                  Navigator.of(context).pop();
                  unawaited(_playMix());
                }
              }
            : null,
        title: title,
        subtitle: subtitle,
        colors: colors,
        stream: stream,
        emptyMessage:
            'No se pudo armar el mix. Revisa tu conexión e inténtalo de nuevo.',
      ),
    ));
  }

  Future<void> _playMix() async {
    final artists = await MixService.tunedArtists();
    if (!mounted) return;
    if (!await MixService.online()) {
      if (mounted) _offlineMix(artists);
      return;
    }
    if (!mounted) return;
    if (artists.isEmpty) {
      // Sin historial: se piden bandas en vez de un aviso sin salida.
      if (await SeedBandsScreen.open(context) && mounted) await _playMix();
      return;
    }
    _openMix(
      'Tu mix',
      'Con tus artistas favoritos',
      AppPalettes.wine,
      MixService.buildMix(artists, pick: 30, perArtist: 10),
    );
  }
}
