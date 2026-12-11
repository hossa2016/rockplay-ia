import '../../screens/radio_screen.dart';
import '../../screens/lessons_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../widgets/recognize_sheet.dart';
import '../../widgets/tip_card.dart';

import '../../models/song.dart';
import '../../services/music_mode.dart';
import '../../theme/app_theme.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../../widgets/undo.dart';
import '../../widgets/state_views.dart';
import '../../services/lyrics_service.dart';
import '../../screens/song_list_screen.dart';
import '../../screens/dj_screen.dart';
import '../../screens/artist_screen.dart';
import '../../services/mix_service.dart';
import '../../core/providers.dart';
import 'search_viewmodel.dart';
import '../../core/format.dart';
import '../../core/app_navigator.dart';


/// Pestaña Buscar. Solo dibuja: el estado y las búsquedas están en
/// [SearchViewModel]. Aquí queda lo que es de la interfaz: el campo de
/// texto, el teclado y la navegación.
class SearchScreen extends ConsumerStatefulWidget {
  final String hint;

  const SearchScreen({super.key, this.hint = 'Artista o canción'});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();

  SearchViewModel get _vm => ref.read(searchViewModelProvider.notifier);

  @override
  void initState() {
    super.initState();
    AppNavigator.searchQuery.addListener(_wantQuery);
    // La pestaña se construye al abrirla: atiende lo que se pidió antes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wantQuery();
    });
    _controller.addListener(() => _vm.onTyping(_controller.text));
  }

  @override
  void dispose() {
    AppNavigator.searchQuery.removeListener(_wantQuery);
    _controller.dispose();
    super.dispose();
  }

  void _wantQuery() {
    final q = AppNavigator.searchQuery.value;
    if (q == null || q.isEmpty) return;
    AppNavigator.searchQuery.value = null;
    _useSuggestion(q);
  }

  Future<void> _search() async {
    if (_controller.text.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    await _vm.search(_controller.text);
  }

  void _useSuggestion(String q) {
    _controller.text = q;
    unawaited(_search());
  }

  void _clearHistory() {
    final old = _vm.clearHistory();
    showUndo(context, 'Búsquedas recientes borradas', () async {
      if (mounted) _vm.restoreHistory(old);
    });
  }

  Widget _suggestBox(List<String> sugs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: context.palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          side: BorderSide(color: context.palette.outline),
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

  /// Un género abre su mix armado (como en Inicio); si no hay, busca.
  void _openGenre(String name) {
    final d = SearchLogic.mixFor(name);
    if (d == null) {
      _useSuggestion(name);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SongListScreen(
        title: d.title,
        subtitle: d.subtitle,
        colors: d.colors,
        stream: MixService.buildMix(MixService.pool(d),
            pick: 70, perArtist: 4, keepOrder: true),
        emptyMessage:
            'No se pudo armar el mix. Revisa tu conexión e inténtalo de nuevo.',
      ),
    ));
  }

  Widget _genreTile(String name, int i) {
    final c = context.palette.cards[i % context.palette.cards.length];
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
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ArtistScreen(name: a.name))),
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: context.palette.outline),
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
            ),
            child: Row(children: [
              ClipOval(
                child: a.picture.isEmpty
                    ? Container(
                        width: 56,
                        height: 56,
                        color: context.palette.surfaceHigh,
                        child: Icon(Icons.person_rounded,
                            color: context.palette.textDim))
                    : Image.network(a.picture,
                        width: 56,
                        height: 56,
                        cacheWidth: 168,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                            width: 56,
                            height: 56,
                            color: context.palette.surfaceHigh)),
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
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('Artista · Ver discos ›',
                        style: TextStyle(
                            fontSize: AppType.label, color: context.palette.textDim)),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  foregroundColor: context.palette.redText,
                  side: BorderSide(color: context.palette.outline),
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
                  color: context.palette.surfaceHigh,
                  shape: StadiumBorder(
                      side: BorderSide(color: context.palette.outline)),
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

  /// Buscar por letra: «la que dice algo de una luz que no se apaga…».
  Future<void> _byLyric() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: FutureBuilder<List<(String, String, String)>>(
          future: LyricsService.instance.byLyric(q),
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final l = snap.data ?? const [];
            return ListView(shrinkWrap: true, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                    l.isEmpty ? 'No encontré esa letra.' : 'Canciones con esa letra',
                    style: const TextStyle(
                        fontSize: AppType.title, fontWeight: FontWeight.w800)),
              ),
              for (final (a, t, line) in l)
                ListTile(
                  title: Text('$t · $a',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: line.isEmpty
                      ? null
                      : Text('«$line»',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: context.palette.amber, fontStyle: FontStyle.italic)),
                  onTap: () {
                    Navigator.of(c).pop();
                    _useSuggestion('$a $t');
                  },
                ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _body(SearchState s) {
    // Lo del teléfono sale de una vez; internet llega después.
    if (s.loading) {
      return Column(children: [
        Flexible(child: SingleChildScrollView(child: _localMatches(s))),
        const Expanded(child: SkeletonList()),
      ]);
    }
    if (s.error != null) {
      // Sin internet igual se ve lo que tienes en el teléfono.
      return ListView(children: [
        _localMatches(s),
        StateMessage(
          icon: Icons.cloud_off_rounded,
          title: 'Sin conexión',
          message: s.error!,
          actionLabel: 'Reintentar',
          onAction: _search,
          isError: true,
        ),
      ]);
    }
    if (!s.searched) return _intro(s);
    final results = s.results;
    if (results.isEmpty) {
      return ListView(children: [
        _localMatches(s),
        StateMessage(
          icon: Icons.search_off_rounded,
          title: 'Sin resultados en internet',
          message: 'Prueba con otro nombre, o si recuerdas un pedazo de la letra, búscala por letra.',
          actionLabel: '¿Buscar por letra?',
          onAction: _byLyric,
        ),
      ]);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: s.filter == 2 ? 1 : results.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _filterChips(s.filter),
              if (s.filter != 1)
                AnimatedSize(
                  duration: AppMotion.of(context, AppMotion.base),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _artistRow(s),
                ),
              const TipCard(
                  id: 'buscar_resultados',
                  text: 'Mantén pulsada una canción para más opciones.'),
              _localMatches(s),
              if (s.filter != 2)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: SectionTitle('Canciones',
                              padding: const EdgeInsets.fromLTRB(0, 8, 0, 4)),
                        ),
                        Text(
                            s.more
                                ? '${results.length} · cargando más…'
                                : '${results.length}',
                            style: TextStyle(
                                fontSize: AppType.label,
                                color: context.palette.textFaint)),
                      ]),
                      if (SearchLogic.looksLikeLyric(_controller.text))
                        TextButton.icon(
                          style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 40)),
                          onPressed: _byLyric,
                          icon: const Icon(Icons.lyrics_outlined, size: 18),
                          label: const Text(
                              '¿Es parte de una letra? Buscar por letra'),
                        ),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 48)),
                            onPressed: () => playSongs(context, results, 0,
                                source: 'Búsqueda'),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Reproducir'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                                side: BorderSide(color: context.palette.outline)),
                            onPressed: () {
                              final list = List<Song>.of(results)..shuffle();
                              playSongs(context, list, 0, source: 'Búsqueda');
                            },
                            icon: const Icon(Icons.shuffle_rounded),
                            label: const Text('Aleatorio'),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
            ],
          );
        }
        final idx = i - 1;
        return FadeIn(
          order: idx,
          child: MusicCard(
            song: results[idx],
            onTap: () => playSongs(context, results, idx, source: 'Búsqueda'),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(searchViewModelProvider);
    final general = ref.watch(musicModeProvider) == MusicMode.general;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            AppSearchField(
              controller: _controller,
              hint: general && widget.hint == 'Artista o canción'
                  ? 'Artista, canción o género'
                  : widget.hint,
              onSubmit: _search,
              onMic: () async {
                final q = await showRecognizeSheet(context);
                if (q == null || !mounted) return;
                _useSuggestion(q);
              },
            ),
            if (s.showSuggestions) _suggestBox(s.suggestions),
            const SizedBox(height: 4),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: KeyedSubtree(
                  key: ValueKey<String>(
                      '${s.loading}-${s.searched}-${s.error != null}-${s.searchId}-${s.results.isEmpty}'),
                  child: _body(s),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
