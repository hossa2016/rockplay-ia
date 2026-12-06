part of '../player_screen.dart';

extension _PlayerActions on _PlayerScreenState {
  Future<void> _confirmBlock() async {
    final s = pb.song.value;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('¿Bloquear este artista?'),
        content: Text(
            'No volverá a salir «${s.artist}» en búsquedas ni mixes. Lo desbloqueas en Ajustes → Filtros.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Bloquear',
                  style: TextStyle(color: AppColors.redText))),
        ],
      ),
    );
    if (ok == true) await _block();
  }

  Future<void> _toggleAutoSave() async {
    final m = ScaffoldMessenger.of(context);
    void say(String t) => m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, content: Text(t)));
    if (AutoSave.instance.on.value) {
      final n = AutoSave.instance.savedCount.value;
      await AutoSave.instance.disable();
      say(n == 0
          ? 'Ya no se guarda lo que escuchas.'
          : 'Listo: se guardaron $n. Están en Mi música → Listas → Descargadas.');
      return;
    }
    final err = await AutoSave.instance.enable();
    if (err != null) {
      say(err);
      return;
    }
    say('Cada canción que suene completa se guardará sola. La que ya va a la mitad no.');
  }

  /// Chromecast / TV: abre el mismo video en la app de YouTube, en el
  /// mismo segundo, y pausa aquí. Allí se toca el botón de transmitir.
  Future<void> _watchOnTv() async {
    final s = pb.song.value;
    if (s == null) return;
    final t = pb.position.value.inSeconds;
    final url = s.videoId.isNotEmpty
        ? 'https://www.youtube.com/watch?v=${s.videoId}&t=${t}s'
        : 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${s.artist} ${s.title}')}';
    await PlaybackService.instance.pause();
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(ok
            ? 'Se abrió en YouTube: toca el ícono de transmitir para verla en la TV.'
            : 'No pude abrir YouTube en este teléfono.'),
      ));
  }

  /// «No me gusta…»: descansar 30 días, no volver a ponerla o bloquear
  /// al artista, en una sola hoja.
  Future<void> _dislike() async {
    final s = pb.song.value;
    if (s == null) return;
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.bedtime_outlined),
            title: const Text('Descansar esta canción 30 días'),
            subtitle: const Text('Después vuelve a sonar sola'),
            onTap: () => Navigator.pop(c, 'rest'),
          ),
          ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.thumb_down_alt_outlined),
            title: const Text('No volver a poner esta canción'),
            onTap: () => Navigator.pop(c, 'nosong'),
          ),
          ListTile(
            minTileHeight: 56,
            leading: Icon(Icons.block_rounded, color: AppColors.redText),
            title: Text('Bloquear a ${s.artist}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.redText)),
            onTap: () => Navigator.pop(c, 'block'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!mounted || v == null) return;
    switch (v) {
      case 'rest':
        await BlockService.instance.rest(s);
        pb.bumpLibrary();
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            persist: false,
            content: Text('«${s.title}» descansa 30 días.'),
            action: SnackBarAction(
              label: 'Deshacer',
              onPressed: () async {
                await BlockService.instance.unrest(s);
                pb.bumpLibrary();
              },
            ),
          ));
        PlaybackService.instance.next();
      case 'nosong':
        await _blockSong();
      case 'block':
        await _confirmBlock();
    }
  }

  /// Solo esta canción (el artista sigue sonando). Pasa a la siguiente.
  Future<void> _blockSong() async {
    final s = pb.song.value;
    if (s == null) return;
    await BlockService.instance.addSong(s);
    final label = BlockService.songLabel(s);
    pb.bumpLibrary();
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        content: Text('No volverá a sonar «${s.title}».'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            await BlockService.instance.removeSong(label);
            pb.bumpLibrary();
          },
        ),
      ));
    PlaybackService.instance.next();
  }

  Future<void> _block() async {
    final s = pb.song.value;
    if (s == null) return;
    final name = s.artist
        .replaceAll(
            RegExp(r'\s*(-\s*topic|vevo|oficial|official)\s*$',
                caseSensitive: false),
            '')
        .trim();
    if (name.isEmpty) return;
    await BlockService.instance.add(name);
    pb.bumpLibrary();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, 
        content: Text('Listo: no volverá a salir «$name».'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            await BlockService.instance.remove(name);
            pb.bumpLibrary();
          },
        ),
      ));
    if (PlaybackService.instance.hasNext) PlaybackService.instance.next();
  }

  void _openArtist() {
    final s = pb.song.value;
    if (s == null || s.isRadio) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ArtistScreen(name: _info?.artist ?? s.artist)));
  }
}
