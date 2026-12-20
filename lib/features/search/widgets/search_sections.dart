part of '../search_screen.dart';

/// Partes de la pantalla de búsqueda: sugerencias, géneros, filtros, fila
/// del artista, «En tu teléfono» e inicio. Separado de search_screen.dart
/// solo para ordenar: mismo código.
extension _SearchSections on _SearchScreenState {
  Widget _suggestBox(List<String> sugs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: glassFill(context, context.palette.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          side: BorderSide(color: glassEdge(context, context.palette.outline)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final t in sugs.take(6))
            InkWell(
              onTap: () => _useSuggestion(t),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    Icon(
                        t.contains(' - ')
                            ? Icons.music_note_rounded
                            : Icons.person_rounded,
                        size: 20,
                        color: context.palette.textDim),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: AppType.bodySm,
                              fontWeight: FontWeight.w600)),
                    ),
                    Icon(Icons.north_west_rounded,
                        size: 18, color: context.palette.textFaint),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _label(String t, {String? action, VoidCallback? onAction}) =>
      SectionTitle(t,
          actionLabel: action,
          onAction: onAction,
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 8));


  Widget _genreTile(String name, int i) {
    final c = context.palette.cards[i % context.palette.cards.length];
    final r = context.look.r(AppRadius.lg);
    // Cristal: tarjeta de vidrio con el color del género en una esquina.
    if (glassOn(context)) {
      return GlassCardBox(
        radius: r,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(r),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openGenre(name),
            child: Stack(children: [
              Positioned(
                right: -16,
                bottom: -16,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: c),
                  ),
                ),
              ),
              Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.all(14),
                child: Text(name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: AppType.body,
                        height: 1.1)),
              ),
              if (SearchLogic.mixFor(name) != null)
                const Positioned(
                  right: 8,
                  bottom: 8,
                  child: Icon(Icons.play_arrow_rounded,
                      size: 20, color: Colors.white),
                ),
            ]),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c,
          ),
        ),
        child: InkWell(
          onTap: () => _openGenre(name),
          child: Stack(children: [
            Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.all(14),
              child: Text(name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppType.body,
                      height: 1.1)),
            ),
            // ▶ solo si el género tiene mix (si no, toca para buscar).
            if (SearchLogic.mixFor(name) != null)
              const Positioned(
                right: 8,
                bottom: 8,
                child: Icon(Icons.play_arrow_rounded,
                    size: 20, color: Colors.white),
              ),
          ]),
        ),
      ),
    );
  }

  /// Filtros: Todo · Canciones · Artistas · Letra · Emisoras.
  Widget _filterChips(int filter) {
    Widget chip(String label, bool sel, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
              label: Text(label), selected: sel, onSelected: (_) => onTap()),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(children: [
        chip('Todo', filter == 0, () => _vm.setFilter(0)),
        chip('Canciones', filter == 1, () => _vm.setFilter(1)),
        chip('Artistas', filter == 2, () => _vm.setFilter(2)),
        chip('Letra', false, _byLyric),
        chip('Emisoras', false, () => Navigator.of(context).push(
            MaterialPageRoute<void>(
                builder: (_) =>
                    RadioScreen(initialQuery: _controller.text.trim())))),
      ]),
    );
  }

  /// Fila «Artista» arriba de las canciones.
  Widget _artistRow(SearchState s) {
    // Sin esqueleto: la fila entra deslizándose solo si hay coincidencia
    // (antes aparecía un brillo que luego desaparecía y la lista saltaba).
    final a = s.shownArtist;
    if (a == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        color: glassFill(context, context.palette.surface),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ArtistScreen(name: a.name))),
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: glassEdge(context, context.palette.outline)),
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
            ),
            child: Row(children: [
              ClipOval(
                child: a.picture.isEmpty
                    ? Container(
                        width: 56,
                        height: 56,
                        color: glassFill(context, context.palette.surfaceHigh),
                        child: Icon(Icons.person_rounded,
                            color: context.palette.textDim))
                    : SizedBox(
                        width: 56,
                        height: 56,
                        child: SavedImage(a.picture,
                            cacheWidth: 168,
                            error: ColoredBox(
                                color: glassFill(context, context.palette.surfaceHigh)))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: AppType.bodyLg, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('Artista · Ver discos ›',
                        style: TextStyle(
                            fontSize: AppType.label, color: context.palette.textDim)),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: context.palette.redText,
                  side: BorderSide(color: glassEdge(context, context.palette.outline)),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => openArtistMix(context, a.name),
                child: const Text('Mix ▸'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// «En tu teléfono»: tus MP3 y descargadas que coinciden, primero (suenan
  /// sin datos). Usa la última búsqueda hecha, no lo que se va escribiendo.
  Widget _localMatches(SearchState s) {
    final hits = ref.watch(localHitsProvider(s.query));
    if (hits.isEmpty) return const SizedBox.shrink();
    final shown = s.localAll ? hits.take(100).toList() : hits.take(5).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [
          Expanded(
            child: SectionTitle('En tu teléfono',
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 4)),
          ),
          if (hits.length > 5)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _vm.toggleLocalAll,
              child: Text(s.localAll
                  ? 'Ver menos'
                  : hits.length > 100
                      ? 'Ver 100 de ${thousands(hits.length)}'
                      : 'Ver todas (${hits.length})'),
            )
          else
            Text('${hits.length}',
                style: TextStyle(
                    fontSize: AppType.label, color: context.palette.textFaint)),
        ]),
      ),
      for (var i = 0; i < shown.length; i++)
        MusicCard(
          song: shown[i],
          onTap: () => playSongs(context, hits, i, source: 'Búsqueda'),
          trailing: Icon(Icons.offline_pin_rounded,
              size: 20, color: context.palette.amber),
        ),
    ]);
  }

  Widget _intro(SearchState s) {
    final general = ref.watch(musicModeProvider) == MusicMode.general;
    final genres = SearchLogic.genres(
        general: general,
        filter: s.genreFilter,
        favGenres: ref.watch(favGenresProvider));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        // Aprender: rutas de historia narradas.
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: ListTile(
            leading: Icon(Icons.school_rounded, color: context.palette.amber),
            title: const Text('Lecciones de historia',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Escucha cómo nació cada género, con datos narrados',
                style: TextStyle(color: context.palette.textDim)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const LessonsScreen())),
          ),
        ),
        if (s.history.isNotEmpty) ...[
          const SizedBox(height: 10),
          _label('Recientes', action: 'Borrar', onAction: _clearHistory),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in s.history)
                Material(
                  color: glassFill(context, context.palette.surfaceHigh),
                  shape: StadiumBorder(
                      side: BorderSide(color: glassEdge(context, context.palette.outline))),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _useSuggestion(h),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Text(h,
                          style: const TextStyle(
                              fontSize: AppType.label, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        _label('Explorar por género'),
        // Filtros de la grilla de géneros, justo debajo de su título.
        if (general)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Dense(
                child: Row(children: [
                  for (final f in SearchLogic.genreFilters)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f),
                        selected: s.genreFilter == f,
                        onSelected: (_) => _vm.setGenreFilter(f),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        Dense(child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.3,
          children: [
            for (var i = 0; i < genres.length; i++) _genreTile(genres[i], i)
          ],
        )),
      ],
    );
  }
}
