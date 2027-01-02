import '../../core/app_routes.dart';
import '../../widgets/liquid_glass.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../widgets/recognize_sheet.dart';
import '../../widgets/tip_card.dart';
import '../../widgets/cover_art.dart';

import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../../widgets/undo.dart';
import '../../widgets/state_views.dart';
import '../dj/dj_screen.dart';
import '../../core/providers.dart';
import '../../data/repositories/search_repository.dart';
import 'search_viewmodel.dart';
import '../../core/format.dart';
import '../../core/app_navigator.dart';
import '../../data/repositories/concert_peek_repository.dart';

part 'widgets/search_sections.dart';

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

  // Próximos conciertos de la banda que buscaste (de los ya guardados).
  String _concertFor = '';
  List<Concert> _concerts = const [];

  void _watchConcerts(SearchState s) {
    final q = s.searched ? s.query.trim() : '';
    if (q == _concertFor) return;
    _concertFor = q;
    if (q.isEmpty) {
      if (_concerts.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _concerts = const []);
        });
      }
      return;
    }
    ref.read(concertPeekRepositoryProvider).forBand(q).then((l) {
      if (mounted && _concertFor == q) setState(() => _concerts = l);
    }).catchError((Object _) {});
  }

  Widget _bandConcerts() {
    if (_concerts.isEmpty) return const SizedBox.shrink();
    final band = _concertFor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        color: glassFill(context, context.palette.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          side: BorderSide(color: context.palette.amber, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.router.openConcerts(band: band),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.confirmation_number_rounded,
                    size: 18, color: context.palette.amber),
                const SizedBox(width: 8),
                Text('Próximos conciertos',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.palette.amber)),
              ]),
              const SizedBox(height: 6),
              for (final c in _concerts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    SizedBox(
                      width: 44,
                      child: c.date == null
                          ? Text('Por\nconf.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: context.palette.amber))
                          : Column(children: [
                              Text(kMonthsShort[c.date!.month - 1].toUpperCase(),
                                  style: TextStyle(
                                      fontSize: AppType.caption,
                                      fontWeight: FontWeight.w800,
                                      color: context.palette.amber)),
                              Text('${c.date!.day}',
                                  style: const TextStyle(
                                      fontSize: AppType.bodyLg,
                                      fontWeight: FontWeight.w800)),
                            ]),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.venue.isEmpty ? c.band : c.venue,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                                [c.city, if (c.date == null) c.when]
                                    .where((x) => x.isNotEmpty)
                                    .join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: context.palette.textDim,
                                    fontSize: AppType.label)),
                          ]),
                    ),
                  ]),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: Text('Ver todos →',
                    style: TextStyle(
                        fontSize: AppType.label,
                        color: context.palette.amber)),
              ),
            ]),
          ),
        ),
      ),
    );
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

  /// Un género abre su mix armado (como en Inicio); si no hay, busca.
  void _openGenre(String name) {
    final d = SearchLogic.mixFor(name);
    if (d == null) {
      _useSuggestion(name);
      return;
    }
    context.router.openSongList(SongListArgs(title: d.title,
        subtitle: d.subtitle,
        colors: d.colors,
        stream: ref.read(genreMixProvider)(d),
        emptyMessage:
            'No se pudo armar el mix. Revisa tu conexión e inténtalo de nuevo.',));
  }

  void _openDownloaded() {
    final songs = ref.read(downloadedSongsProvider)();
    context.router.openSongList(SongListArgs(
      title: 'Descargadas',
      subtitle: '${songs.length} canciones · suenan sin internet',
      songs: songs,
    ));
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
          future: ref.read(byLyricProvider)(q),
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
                GlassRow(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), child: ListTile(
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
                )),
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
        // Sin internet: lo guardado en el teléfono suena igual.
        if (ref.read(downloadedSongsProvider)().isNotEmpty)
          Center(
            child: TextButton.icon(
              onPressed: _openDownloaded,
              icon: const Icon(Icons.download_done_rounded),
              label: const Text('Oír lo descargado'),
            ),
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
              _bandConcerts(),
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
                              minimumSize: const Size(0, 48)),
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
    _watchConcerts(s);
    final general = ref.watch(isGeneralProvider);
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
