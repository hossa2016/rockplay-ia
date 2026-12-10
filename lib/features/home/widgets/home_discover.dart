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
