part of '../library_screen.dart';

/// Lista de canciones, pestaña de listas y acciones sobre ellas.
extension _LibraryLists on _LibraryScreenState {
  Widget _list(AsyncValue<LibraryData> data, List<Song> all, SongTab tab,
      SongTabFilter f) {
    final favorites = tab == SongTab.favorites;
    if (!data.hasValue) {
      if (data.hasError) {
        return StateMessage(
          icon: Icons.error_outline_rounded,
          title: 'No se pudo cargar',
          message: 'Hubo un problema al leer tu biblioteca.',
          actionLabel: 'Reintentar',
          onAction: _vm.reload,
          isError: true,
        );
      }
      return const SkeletonList();
    }
    if (all.isEmpty) {
      final other = favorites ? data.value!.otherFavorites : 0;
      final general = ref.read(musicModeProvider) == MusicMode.general;
      final otherName = LibraryLogic.otherModeName(general);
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
                  ? () => MusicModeService.set(
                      general ? MusicMode.rock : MusicMode.general)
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
    final animate = !_shown.contains(tab);
    if (animate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _shown.add(tab));
    }
    final songs = LibraryLogic.apply(all, f);
    final source = favorites ? 'Favoritos' : 'Historial';
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: songs.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          // Una sola fila: Reproducir a la izquierda; lupa, orden y borrar
          // como íconos. El buscador solo aparece al tocar la lupa.
          const sortNames = LibraryLogic.sortNames;
          final searching = f.searching;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${thousands(songs.length)} ${songs.length == 1 ? 'canción' : 'canciones'}'
                  ' · ${sortNames[f.sort]}',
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
                            : () => playSongs(context, songs, 0, source: source),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (all.length > 6)
                      IconButton(
                        tooltip: 'Buscar en esta lista',
                        isSelected: searching,
                        icon: const Icon(Icons.search_rounded),
                        onPressed: () {
                          if (searching) _qcs[tab]!.clear();
                          _vm.toggleSearch(tab);
                        },
                      ),
                    PopupMenuButton<int>(
                      tooltip: 'Ordenar',
                      icon: const Icon(Icons.sort_rounded),
                      initialValue: f.sort,
                      onSelected: (v) => _vm.setSort(tab, v),
                      itemBuilder: (_) => [
                        for (var j = 0; j < sortNames.length; j++)
                          CheckedPopupMenuItem(
                            value: j,
                            checked: f.sort == j,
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
                      controller: _qcs[tab],
                      autofocus: f.query.isEmpty,
                      onChanged: (v) => _vm.setQuery(tab, v),
                      decoration: InputDecoration(
                        hintText: 'Buscar en esta lista',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          tooltip: 'Cerrar búsqueda',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _qcs[tab]!.clear();
                            _vm.closeSearch(tab);
                          },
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
            onTap: () => playSongs(context, songs, idx, source: source),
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
    final undo = await _vm.deleteList(p);
    if (undo == null || !mounted) return;
    showUndo(context, 'Lista «${p.name}» borrada', undo);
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
    final vm = _vm;
    final (_, close) = showProgress(context,
        ImportService.isYoutube(text) ? 'Leyendo la lista de YouTube…' : 'Importando…');
    final msg = await vm.importText(text);
    close();
    _say(msg);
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
    // (género, década, ánimo y artistas que nombres). Se puede cancelar.
    var cancelled = false;
    final vm = _vm;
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
    final msg = await vm.aiList(t, cancelled: () => cancelled);
    if (msg == null || cancelled) return;
    nav.pop();
    _say(msg);
  }

  Future<void> _newList() async {
    final name = await askPlaylistName(context);
    if (name == null) return;
    await _vm.newList(name);
  }

  Future<void> _listAction(Playlist p, String v) async {
    final vm = _vm;
    switch (v) {
      case 'pin':
        await vm.togglePin(p);
      case 'rename':
        final n = await askPlaylistName(context);
        if (n != null) await vm.rename(p, n);
      case 'energy':
        final (set, close) =
            showProgress(context, 'Midiendo la energía de cada canción…');
        final msg = await vm.sortByEnergy(p, set);
        close();
        _say(msg);
      case 'both':
        _say(await vm.toggleBoth(p));
      default:
        await _deleteList(p);
    }
  }

  Widget _listsTab(LibraryData d) {
    final general = ref.watch(musicModeProvider) == MusicMode.general;
    final followed = ref.watch(followedArtistsProvider).value?.length ?? 0;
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
        if (d.lists.isEmpty && d.others.isEmpty)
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
        if (d.others.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.swap_horiz_rounded, color: AppColors.textDim),
            title: Text(
                'Tienes ${d.others.length} ${d.others.length == 1 ? 'lista' : 'listas'} en ${LibraryLogic.otherModeName(general)}',
                style: TextStyle(color: AppColors.textDim)),
            trailing: Text('Ver ›',
                style: TextStyle(
                    color: AppColors.redText, fontWeight: FontWeight.w700)),
            onTap: () => _showOthers(d.others),
          ),
        for (final p in d.lists)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 52,
              height: 52,
              child: CoverArt(
                  url: p.songs.isEmpty ? '' : p.songs.first.image, radius: AppRadius.sm),
            ),
            title: Row(children: [
              if (d.pinned.contains(p.id))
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
              onSelected: (v) => _listAction(p, v),
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'pin',
                    child: Text(d.pinned.contains(p.id)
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
                onRemove: (s) => _vm.removeSong(p, s),
                onDeleteList: () async {
                  Navigator.of(context).pop();
                  await _deleteList(p);
                },
              ),
            )),
          ),
        // Al final: se usa poco.
        // Artistas que sigues: antes no había dónde verlos.
        if (followed > 0)
          ListTile(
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
            title: Text('Artistas que sigues ($followed)',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Te aviso si anuncian concierto en Colombia',
                style: TextStyle(color: AppColors.textDim)),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const FollowedArtistsScreen()));
              ref.invalidate(followedArtistsProvider);
            },
          ),
      ],
    );
  }
}
