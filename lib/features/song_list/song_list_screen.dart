import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../data/repositories/list_suggest_repository.dart';
import '../../data/repositories/song_list_repository.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/mini_player.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/state_views.dart';
import '../../widgets/undo.dart';

/// Lista de canciones con botones Aleatorio / En orden. Sirve para mixes
/// (llegan por [stream]) y para listas propias ([songs] + [onRemove]).
class SongListScreen extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final List<Color>? _colors;
  List<Color> get colors => _colors ?? AppPalettes.wine;
  final Stream<List<Song>>? stream;
  final List<Song>? songs;
  final Future<void> Function(Song song)? onRemove;
  final VoidCallback? onDeleteList;
  final String emptyMessage;
  /// Lista propia de donde salen las canciones (para «Deshacer» al quitar).
  final String? playlistId;
  /// «Afinar» (solo Tu mix).
  final VoidCallback? onTune;

  const SongListScreen({
    this.onTune,
    super.key,
    required this.title,
    this.subtitle = '',
    List<Color>? colors,
    this.stream,
    this.songs,
    this.onRemove,
    this.onDeleteList,
    this.emptyMessage = 'No hay canciones todavía.',
    this.playlistId,
  }) : _colors = colors;

  @override
  ConsumerState<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends ConsumerState<SongListScreen> {
  List<Song> _songs = <Song>[];
  bool _loading = false;
  StreamSubscription<List<Song>>? _sub;

  @override
  void initState() {
    super.initState();
    final st = widget.stream;
    if (st != null) {
      _loading = true;
      _sub = st.listen(
        (l) {
          if (mounted) setState(() => _songs = l);
        },
        onError: (Object _) {
          if (mounted) setState(() => _loading = false);
        },
        onDone: () {
          if (mounted) setState(() => _loading = false);
        },
      );
    } else {
      _songs = List<Song>.of(widget.songs ?? const <Song>[]);
    }
    if (widget.playlistId != null) unawaited(_loadSuggest());
  }

  // «Sugeridas»: solo en listas propias, con al menos 3 canciones.
  List<Song> _suggest = const [];
  final Set<String> _added = <String>{};

  Future<void> _loadSuggest() async {
    if (_songs.length < 3) return;
    final got =
        await ref.read(listSuggestRepositoryProvider).suggestFor(_songs);
    if (mounted && got.isNotEmpty) setState(() => _suggest = got);
  }

  Future<void> _addSuggested(Song s) async {
    final id = widget.playlistId;
    if (id == null) return;
    final ok = await ref.read(listSuggestRepositoryProvider).add(id, s);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _added.add(s.matchKey);
        _songs.add(s);
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Añadida «${s.title}»'
            : '«${s.title}» ya estaba en la lista')));
  }

  Widget _suggestSection() {
    final left = [for (final s in _suggest) if (!_added.contains(s.matchKey)) s];
    if (left.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
          child: Text('Sugeridas',
              style: Theme.of(context).textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Parecidas a lo que tiene esta lista.',
              style: TextStyle(
                  color: context.palette.textDim, fontSize: AppType.label)),
        ),
        for (final s in left)
          MusicCard(
            song: s,
            onTap: () => playSongs(context, left, left.indexOf(s),
                source: 'Sugeridas · ${widget.title}'),
            trailing: IconButton(
              tooltip: 'Añadir a la lista',
              icon: Icon(Icons.add_circle_outline_rounded,
                  color: context.palette.amber),
              onPressed: () => _addSuggested(s),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _remove(Song song, int idx) async {
    await widget.onRemove!(song);
    if (!mounted) return;
    setState(() => _songs.removeAt(idx));
    final id = widget.playlistId;
    if (id == null) return;
    final repo = ref.read(songListRepositoryProvider);
    showUndo(context, 'Quitada «${song.title}»', () async {
      await repo.restore(id, song, idx);
      if (mounted) {
        setState(() => _songs.insert(idx.clamp(0, _songs.length), song));
      }
    });
  }

  void _shuffle() {
    if (_songs.isEmpty) return;
    final l = List<Song>.of(_songs)..shuffle();
    playSongs(context, l, 0, source: widget.title);
  }

  /// Volver, afinar, compartir y borrar.
  Widget _bar() => Row(
    children: [
      IconButton(
        tooltip: 'Volver',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      const Spacer(),
      if (widget.onTune != null)
        IconButton(
          tooltip: 'Afinar Tu mix',
          icon: const Icon(Icons.tune_rounded),
          onPressed: widget.onTune,
        ),
      if (_songs.isNotEmpty)
        IconButton(
          tooltip: 'Compartir lista',
          icon: const Icon(Icons.share_rounded),
          onPressed: () =>
              ref.read(songListRepositoryProvider).share(widget.title, _songs),
        ),
      if (widget.onDeleteList != null)
        IconButton(
          tooltip: 'Borrar lista',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: widget.onDeleteList,
        ),
    ],
  );

  /// Título, cuántas canciones y los botones.
  List<Widget> _info() => [
        Text(widget.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.displaySmall),
        if (widget.subtitle.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(widget.subtitle,
              style: TextStyle(color: context.palette.textDim)),
        ],
        const SizedBox(height: 6),
        Text(
          _loading
              ? '${thousands(_songs.length)} canciones · cargando más…'
              : '${thousands(_songs.length)} canciones',
          style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _songs.isEmpty
                  ? null
                  : () => playSongs(context, _songs, 0, source: widget.title),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Reproducir'),
            ),
            OutlinedButton.icon(
              // Sobre el vidrio, blanco: el color del modo casi no se leía.
              style: glassOn(context)
                  ? OutlinedButton.styleFrom(
                      foregroundColor: AppColors.text,
                      side: BorderSide(
                          color: glassEdge(context, context.palette.outline)))
                  : null,
              onPressed: _songs.isEmpty ? null : _shuffle,
              icon: const Icon(Icons.shuffle_rounded),
              label: const Text('Aleatorio'),
            ),
          ],
        ),
      ];

  Widget _header() {
    final tint = (widget._colors ?? context.palette.cardWine).first;
    // Cristal: el color de la lista entra suave sobre el fondo vivo y los
    // datos van en una tarjeta de vidrio, como TU MIX en Inicio.
    if (glassOn(context)) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tint.withValues(alpha: 0.55),
              tint.withValues(alpha: 0),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            _bar(),
            const SizedBox(height: 6),
            GlassCardBox(
              radius: context.look.r(AppRadius.xl),
              hero: true,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _info(),
                ),
              ),
            ),
          ]),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint, context.palette.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_bar(), const SizedBox(height: 6), ..._info()],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final glass = glassOn(context);
    final page = Scaffold(
      backgroundColor: glass ? Colors.transparent : context.palette.bg,
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _songs.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) return _header();
          if (i == _songs.length + 1) {
            if (_songs.isEmpty && _loading) {
              return const SkeletonList(count: 6, shrinkWrap: true);
            }
            if (_songs.isEmpty) {
              return StateMessage(
                icon: Icons.queue_music_rounded,
                title: 'Sin canciones',
                message: widget.emptyMessage,
              );
            }
            return _suggestSection();
          }
          final idx = i - 1;
          final song = _songs[idx];
          return FadeIn(
            order: idx < 12 ? idx : 0,
            child: MusicCard(
              song: song,
              onTap: () => playSongs(context, _songs, idx, source: widget.title),
              trailing: widget.onRemove == null
                  ? null
                  : IconButton(
                      tooltip: 'Quitar de la lista',
                      icon: Icon(Icons.remove_circle_outline_rounded,
                          color: context.palette.textFaint),
                      onPressed: () => _remove(song, idx),
                    ),
            ),
          );
        },
      ),
    );
    if (!glass) return page;
    return Stack(fit: StackFit.expand, children: [
      const LiquidBackdrop(),
      page,
    ]);
  }
}
