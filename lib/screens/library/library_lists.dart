part of '../library_screen.dart';

/// Lista de canciones, pestaña de listas y acciones sobre ellas.
extension _LibraryLists on _LibraryScreenState {
  Widget _list(List<Song> songs, {required bool favorites}) {
    if (_loading) return const SkeletonList();
    if (_failed) {
      return StateMessage(
        icon: Icons.error_outline_rounded,
        title: 'No se pudo cargar',
        message: 'Hubo un problema al leer tu biblioteca.',
        actionLabel: 'Reintentar',
        onAction: _load,
        isError: true,
      );
    }
    if (songs.isEmpty) {
      final other = favorites ? _otherFavs : 0;
      final otherName =
          MusicModeService.general ? 'Solo rock' : 'Todos los géneros';
      return favorites
          ? StateMessage(
              icon: Icons.favorite_border_rounded,
              title: 'Aún no tienes favoritos',
              message: other > 0
                  ? 'Toca el corazón en el reproductor para guardar tus temas. Tienes $other en $otherName.'
                  : 'Toca el corazón en el reproductor para guardar tus temas.',
              // Si hay favoritas en el otro modo, se ofrece ir allá.
              actionLabel: other > 0 ? 'Ver en $otherName' : 'Buscar canciones',
              onAction: other > 0
                  ? () => MusicModeService.set(MusicModeService.general
                      ? MusicMode.rock
                      : MusicMode.general)
                  : () {
                      searchHubWantMode.value = 0; // segmento Canciones
                      mainTabWant.value = 1;
                    },
            )
          : const StateMessage(
              icon: Icons.history_rounded,
              title: 'Nada por aquí todavía',
              message: 'Lo que escuches aparecerá en tu historial.',
            );
    }
    final k = favorites ? 0 : 1;
    final animate = !_shown[k];
    if (animate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _shown[k] = true);
    }
    final all = songs;
    final q = _qs[k].trim().toLowerCase();
    if (q.isNotEmpty) {
      songs = songs
          .where((x) =>
              x.title.toLowerCase().contains(q) ||
              x.artist.toLowerCase().contains(q))
          .toList();
    }
    if (_sorts[k] == 1) {
      songs = List<Song>.of(songs)
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (_sorts[k] == 2) {
      songs = List<Song>.of(songs)
        ..sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: songs.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          // Una sola fila: Reproducir a la izquierda; lupa, orden y borrar
          // como íconos. El buscador solo aparece al tocar la lupa.
          const sortNames = ['Recientes', 'A–Z', 'Artista'];
          final searching = _searchOpen[k] || _qs[k].isNotEmpty;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${thousands(songs.length)} ${songs.length == 1 ? 'canción' : 'canciones'}'
                  ' · ${sortNames[_sorts[k]]}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    // El botón ocupa el espacio libre: «Reproducir» no se
                    // parte en dos renglones («Repro/ducir»).
                    Expanded(
                      child: AppButton.primary(
                        label: 'Reproducir',
                        icon: Icons.play_arrow_rounded,
                        onPressed: songs.isEmpty
                            ? null
                            : () => playSongs(context, songs, 0,
                                source: favorites ? 'Favoritos' : 'Historial'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (all.length > 6)
                      IconButton(
                        tooltip: 'Buscar en esta lista',
                        isSelected: searching,
                        icon: const Icon(Icons.search_rounded),
                        onPressed: () => _rebuild(() {
                          _searchOpen[k] = !searching;
                          if (searching) {
                            _qcs[k].clear();
                            _qs[k] = '';
                          }
                        }),
                      ),
                    PopupMenuButton<int>(
                      tooltip: 'Ordenar',
                      icon: const Icon(Icons.sort_rounded),
                      initialValue: _sorts[k],
                      onSelected: (v) => _rebuild(() => _sorts[k] = v),
                      itemBuilder: (_) => [
                        for (var j = 0; j < sortNames.length; j++)
                          CheckedPopupMenuItem(
                            value: j,
                            checked: _sorts[k] == j,
                            child: Text(sortNames[j]),
                          ),
                      ],
                    ),
                    if (!favorites)
                      // Borrar va dentro de un menú: así no se toca sin querer.
                      PopupMenuButton<int>(
                        tooltip: 'Más opciones',
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (_) => _confirmClearHistory(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 0,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.delete_outline_rounded),
                              title: Text('Borrar historial'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (searching) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextField(
                      controller: _qcs[k],
                      autofocus: _qs[k].isEmpty,
                      onChanged: (v) => _rebuild(() => _qs[k] = v),
                      decoration: InputDecoration(
                        hintText: 'Buscar en esta lista',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          tooltip: 'Cerrar búsqueda',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => _rebuild(() {
                            _qcs[k].clear();
                            _qs[k] = '';
                            _searchOpen[k] = false;
                          }),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }
        if (i == 1) return const SizedBox(height: 4);
        final idx = i - 2;
        final song = songs[idx];
        return FadeIn(
          order: idx,
          enabled: animate,
          child: MusicCard(
            song: song,
            onTap: () => playSongs(context, songs, idx, source: favorites ? 'Favoritos' : 'Historial'),
            trailing: favorites
                ? IconButton(
                    tooltip: 'Quitar de favoritos',
                    icon: Icon(Icons.favorite_rounded,
                        color: AppColors.redText),
                    onPressed: () => _unfavorite(song),
                  )
                : null,
          ),
        );
      },
    );
  }

  /// Borra la lista y ofrece «Deshacer».
  Future<void> _deleteList(Playlist p) async {
    final r = await PlaylistService.instance.delete(p.id);
    PlaybackUi.instance.bumpLibrary();
    if (r == null || !mounted) return;
    showUndo(context, 'Lista «${p.name}» borrada', () async {
      await PlaylistService.instance.restore(r.$1, r.$2);
      PlaybackUi.instance.bumpLibrary();
    });
  }

  Future<void> _importList() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Importar lista'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Pega el enlace de una lista pública de YouTube, o una canción por línea: «Artista - Canción». También sirve el CSV de TuneMyMusic (para traer listas de Spotify).',
                style: TextStyle(color: AppColors.textDim, fontSize: AppType.label)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(
                  hintText: 'https://youtube.com/playlist?list=…\nSoda Stereo - De música ligera'),
            ),
          ],
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Importar')),
        ],
      ),
    );
    final text = ctrl.text;
    // Se libera después de la animación de cierre del diálogo.
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    if (ok != true || text.trim().isEmpty || !mounted) return;
    final m = ScaffoldMessenger.of(context);
    final (_, close) = showProgress(context,
        ImportService.isYoutube(text) ? 'Leyendo la lista de YouTube…' : 'Importando…');
    try {
      final (name, songs) = await ImportService.parse(text);
      close();
      if (songs.isEmpty) {
        m.showSnackBar(const SnackBar(
            content: Text('No encontré canciones en eso. Revisa el formato.')));
        return;
      }
      final p = await PlaylistService.instance.create(name);
      final n = await PlaylistService.instance.addMany(p.id, songs);
      PlaybackUi.instance.bumpLibrary();
      m.showSnackBar(SnackBar(content: Text('Lista «$name» con $n canciones.')));
    } catch (_) {
      close();
      m.showSnackBar(const SnackBar(
          content: Text('No se pudo importar (¿la lista es pública?).')));
    }
  }

  Future<void> _aiList() async {
    final c = TextEditingController();
    final t = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Qué lista quieres?'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
              hintText: byMode('Ej: rock en español de los 90 para manejar', 'Ej: salsa de los 90 para manejar'),
              // También se puede decir en voz alta.
              suffixIcon: IconButton(
                tooltip: 'Decirlo por voz',
                icon: Icon(Icons.mic_rounded, color: AppColors.amber),
                onPressed: () async {
                  final t = await listenVoice(d,
                      hint: byMode('Ej: rock en español de los 90', 'Ej: salsa de los 90'));
                  if (t != null) c.text = t;
                },
              )),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(d, c.text.trim()),
              child: const Text('Crear')),
        ],
      ),
    );
    c.dispose();
    if (t == null || t.isEmpty || !mounted) return;
    // Se arma y se guarda sola. Sin clave de IA usa las reglas simples
    // (género, década, ánimo y artistas que nombres).
    final m = ScaffoldMessenger.of(context);
    // Se puede cancelar (la espera ya no es a ciegas).
    var cancelled = false;
    final nav = Navigator.of(context);
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        content: const Row(children: [
          SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5)),
          SizedBox(width: 16),
          Expanded(child: Text('Armando tu lista…')),
        ]),
        actions: [
          TextButton(
              onPressed: () {
                cancelled = true;
                Navigator.pop(d);
              },
              child: const Text('Cancelar')),
        ],
      ),
    ));
    void close() {
      if (!cancelled) nav.pop();
    }
    // Con tus gustos: los artistas que más escuchas guían la lista.
    var taste = '';
    try {
      final mine = (await MixService.personalArtists()).take(8).toList();
      if (mine.isNotEmpty) taste = ' Para guiarte, escucho mucho: ${mine.join(', ')}.';
    } catch (e) { AppLog.w('library_screen', e); }
    try {
      final r = await AssistantService.instance
          .ask('Arma una lista: $t.$taste', const []);
      if (cancelled) return;
      close();
      if (r.songs.isEmpty) {
        m.showSnackBar(const SnackBar(
            persist: false,
            content: Text('No encontré canciones para eso. Prueba con otras palabras.')));
        return;
      }
      final name = r.title.trim().isEmpty ? t : r.title.trim();
      final p = await PlaylistService.instance.create(name);
      int n;
      try {
        n = await PlaylistService.instance.addMany(p.id, r.songs);
      } catch (_) {
        // No queda una lista vacía si algo falló al guardar.
        await PlaylistService.instance.delete(p.id);
        rethrow;
      }
      PlaybackUi.instance.bumpLibrary();
      m.showSnackBar(SnackBar(
          persist: false,
          content: Text(r.source == 'Reglas simples'
              ? 'Lista «$name» con $n canciones (sin IA, con reglas simples).'
              : 'Lista «$name» con $n canciones.')));
    } catch (_) {
      if (cancelled) return;
      close();
      m.showSnackBar(const SnackBar(
          persist: false,
          content: Text('No pude armar la lista. Revisa tu conexión.')));
    }
  }

  Future<void> _newList() async {
    final name = await askPlaylistName(context);
    if (name == null || name.trim().isEmpty) return;
    await PlaylistService.instance.create(name);
    PlaybackUi.instance.bumpLibrary();
  }

  Widget _listsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        // Un solo botón: crear vacía, con IA o importar (antes 3 filas).
        ListTile(
          contentPadding: EdgeInsets.zero,
          minVerticalPadding: 8,
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.redText),
            ),
            child: Icon(Icons.add_rounded, color: AppColors.redText),
          ),
          title: const Text('Nueva lista',
              style: TextStyle(fontWeight: FontWeight.w700)),
          // Lista vacía con un toque; IA e importar a la derecha.
          onTap: _newList,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Crear con IA',
              icon: Icon(Icons.auto_awesome_rounded, color: AppColors.amber),
              onPressed: _aiList,
            ),
            IconButton(
              tooltip: 'Importar lista',
              icon: Icon(Icons.download_rounded, color: AppColors.textDim),
              onPressed: _importList,
            ),
          ]),
        ),
        // Mismo estilo de estado vacío que Favoritos e Historial.
        if (_lists.isEmpty && _others.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: StateMessage(
              icon: Icons.queue_music_rounded,
              title: DownloadService.instance.items.isEmpty
                  ? 'Aún no tienes listas'
                  : 'Aún no creas listas propias',
              message: 'Crea una arriba o guarda la que arme el asistente.',
              compact: true,
            ),
          ),
        // Las listas del otro modo no desaparecen: se ven y se pueden traer.
        if (_others.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.swap_horiz_rounded, color: AppColors.textDim),
            title: Text(
                'Tienes ${_others.length} ${_others.length == 1 ? 'lista' : 'listas'} en ${MusicModeService.general ? 'Solo rock' : 'Todos los géneros'}',
                style: TextStyle(color: AppColors.textDim)),
            trailing: Text('Ver ›',
                style: TextStyle(
                    color: AppColors.redText, fontWeight: FontWeight.w700)),
            onTap: _showOthers,
          ),
        for (final p in _lists)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 52,
              height: 52,
              child: CoverArt(
                  url: p.songs.isEmpty ? '' : p.songs.first.image, radius: AppRadius.sm),
            ),
            title: Row(children: [
              if (_pinned.contains(p.id))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.push_pin_rounded,
                      size: 16, color: AppColors.amber),
                ),
              Expanded(
                child: Text(p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            subtitle: Text(
                '${thousands(p.songs.length)} canciones${p.inBoth ? ' · en los dos modos' : ''}',
                style: TextStyle(color: AppColors.textDim)),
            trailing: PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded,
                  color: AppColors.textDim),
              onSelected: (v) async {
                if (v == 'pin') {
                  await _togglePin(p);
                  return;
                }
                if (v == 'rename') {
                  final n = await askPlaylistName(context);
                  if (n == null || n.trim().isEmpty) return;
                  await PlaylistService.instance.rename(p.id, n);
                } else if (v == 'energy') {
                  final m = ScaffoldMessenger.of(context);
                  final (set, close) = showProgress(
                      context, 'Midiendo la energía de cada canción…');
                  final sorted = await EnergySort.sort(p.songs,
                      progress: (d, t) => set('Midiendo la energía… $d de $t'));
                  close();
                  if (sorted == null) {
                    m.showSnackBar(const SnackBar(
                        content: Text('No encontré el ritmo de suficientes canciones para ordenarla.')));
                    return;
                  }
                  await PlaylistService.instance.setOrder(p.id, sorted);
                  m.showSnackBar(const SnackBar(
                      content: Text('Lista ordenada: sube la energía y luego baja.')));
                } else if (v == 'both') {
                  await PlaylistService.instance.setBoth(p.id, !p.inBoth);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(p.inBoth
                            ? 'Ahora «${p.name}» solo se ve en este modo'
                            : 'Ahora «${p.name}» se ve en los dos modos')));
                  }
                } else {
                  await _deleteList(p);
                  return;
                }
                PlaybackUi.instance.bumpLibrary();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'pin',
                    child: Text(_pinned.contains(p.id)
                        ? 'Dejar de fijar'
                        : 'Fijar arriba')),
                const PopupMenuItem(value: 'rename', child: Text('Renombrar')),
                const PopupMenuItem(value: 'energy', child: Text('Ordenar por energía')),
                PopupMenuItem(
                    value: 'both',
                    child: Text(p.inBoth
                        ? 'Solo en este modo'
                        : 'Mostrar en los dos modos')),
                const PopupMenuItem(value: 'delete', child: Text('Borrar lista')),
              ],
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SongListScreen(
                title: p.name,
                subtitle: 'Tu lista',
                songs: p.songs,
                emptyMessage:
                    'Lista vacía. Guarda canciones desde el reproductor.',
                playlistId: p.id,
                onRemove: (s) async {
                  await PlaylistService.instance.removeSong(p.id, s);
                  PlaybackUi.instance.bumpLibrary();
                },
                onDeleteList: () async {
                  Navigator.of(context).pop();
                  await _deleteList(p);
                },
              ),
            )),
          ),
        // Al final: se usa poco.
        // Artistas que sigues: antes no había dónde verlos.
        FutureBuilder<List<String>>(
          future: RadarService.instance.followed(),
          builder: (context, snap) {
            final n = snap.data?.length ?? 0;
            if (n == 0) return const SizedBox.shrink();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              minVerticalPadding: 8,
              leading: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(AppLook.r(AppRadius.sm)),
                ),
                child: Icon(Icons.notifications_active_rounded,
                    color: AppColors.amber),
              ),
              title: Text('Artistas que sigues ($n)',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Te aviso si anuncian concierto en Colombia',
                  style: TextStyle(color: AppColors.textDim)),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const FollowedArtistsScreen()));
                if (mounted) _rebuild(() {});
              },
            );
          },
        ),
      ],
    );
  }
}
