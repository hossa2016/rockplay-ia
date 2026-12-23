import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_routes.dart';
import '../../core/format.dart';
import '../../data/repositories/dj_repository.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../../theme/swatch.dart';

/// Abre el mix de un artista en su propia pantalla (antes era una
/// pestaña de Buscar que repetía el botón «Mix ▸»).
void openArtistMix(BuildContext context, String artist) {
  context.router.openArtistMix(artist);
}

/// El mix de un artista con su barra de título.
class ArtistMixScreen extends StatelessWidget {
  const ArtistMixScreen({super.key, required this.artist});
  final String artist;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text('Mix de $artist',
                maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: DjScreen(artist: artist),
      );
}

class DjScreen extends ConsumerStatefulWidget {
  /// Artista con el que arranca el mix.
  final String? artist;
  const DjScreen({super.key, this.artist});

  @override
  ConsumerState<DjScreen> createState() => _DjScreenState();
}

class _DjScreenState extends ConsumerState<DjScreen> {
  late final DjRepository _repo = ref.read(djRepositoryProvider);
  final TextEditingController _controller = TextEditingController();
  RadioResult? _radio;
  bool _loading = false;
  String? _message;
  bool _isError = false;
  bool _filling = false;
  StreamSubscription<DjProgress>? _sub;

  List<String> _pinned = <String>[];
  List<String> _auto = <String>[];

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
    final a = widget.artist;
    if (a != null && a.isNotEmpty) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mounted ? _useSuggestion(a) : null);
    }
  }

  Future<void> _loadSuggestions() async {
    _pinned = await _repo.pinned();
    final mine = await _repo.personalArtists();
    final auto = DjLogic.suggestions(_pinned, mine, _repo.seeds, _repo.general);
    if (mounted) setState(() => _auto = auto);
  }

  Future<void> _savePinned() => _repo.savePinned(_pinned);

  Future<void> _addPinned() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Agregar artista'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Nombre del artista'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Agregar')),
        ],
      ),
    );
    final n = (name ?? '').trim();
    if (n.isEmpty) return;
    if (!_pinned.any((e) => e.toLowerCase() == n.toLowerCase())) {
      _pinned.add(n);
      await _savePinned();
    }
    await _loadSuggestions();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    FocusScope.of(context).unfocus();
    await _sub?.cancel();
    setState(() {
      _loading = true;
      _message = null;
      _isError = false;
      _filling = false;
      _radio = null;
    });
    _sub = _repo.mix(name, stop: () => !mounted).listen(
      (p) {
        if (!mounted) return;
        setState(() {
          if (!p.done) {
            // Ya hay una buena base: se muestra y se sigue llenando.
            _loading = false;
            _filling = true;
            _radio = p.result;
            return;
          }
          _loading = false;
          _filling = false;
          if (p.result == null) {
            _message = 'No encontré ese artista. Prueba con otro nombre.';
          } else {
            _radio = p.result;
          }
        });
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _filling = false;
          _isError = true;
          _message = 'No se pudo armar el mix. Revisa tu conexión.';
        });
      },
    );
  }

  void _useSuggestion(String name) {
    _controller.text = name;
    _create();
  }

  void _play(int index) {
    final r = _radio;
    if (r == null) return;
    playSongs(context, r.tracks, index, source: 'Mix de ${widget.artist ?? _controller.text.trim()}');
  }

  void _shuffle() {
    final r = _radio;
    if (r == null) return;
    final list = List<Song>.of(r.tracks)..shuffle();
    playSongs(context, list, 0, source: 'Mix de ${widget.artist ?? _controller.text.trim()}');
  }

  Widget _intro() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        // Explicación en una franja corta (antes ocupaba un tercio de pantalla).
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: context.palette.heroGradient,
            borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          ),
          child: Row(
            children: [
              Icon(Icons.person_search_rounded, color: context.palette.amber, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Escribe un artista y armo un mix con él y '
                  '${_repo.general ? 'artistas parecidos' : 'bandas parecidas'}.',
                  style: const TextStyle(color: Swatch.onArt, height: 1.3),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionTitle('Prueba con',
            actionLabel: 'Otras ↻',
            onAction: _loadSuggestions,
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 8)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _pinned)
              InputChip(
                avatar: Icon(Icons.push_pin_rounded,
                    size: 16, color: context.palette.amber),
                label: Text(s),
                onPressed: () => _useSuggestion(s),
                onDeleted: () async {
                  _pinned.remove(s);
                  await _savePinned();
                  await _loadSuggestions();
                },
              ),
            for (final s in _auto)
              ActionChip(label: Text(s), onPressed: () => _useSuggestion(s)),
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Agregar'),
              onPressed: _addPinned,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _pinned.isNotEmpty
              ? 'Los fijados (con chincheta) los eliges tú. Los demás salen de lo que más escuchas.'
              : 'Salen de lo que más escuchas. Con «Agregar» fijas los tuyos.',
          style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption),
        ),
      ],
    );
  }

  Widget _radioView(RadioResult r) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: r.tracks.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return _radioHeader(r);
        final idx = i - 1;
        return FadeIn(
          order: idx,
          child: MusicCard(song: r.tracks[idx], onTap: () => _play(idx)),
        );
      },
    );
  }

  Widget _radioHeader(RadioResult r) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: context.palette.heroGradient,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.xl)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text('MIX DE ARTISTA', style: context.type.overline),
              ),
              IconButton(
                tooltip: 'Armar otro mix',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() {
                  _radio = null;
                  _filling = false;
                  _controller.clear();
                }),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              r.artistName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            if (r.similar.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Con artistas como ${r.similar.take(5).join(', ')}',
                style: const TextStyle(
                  color: Swatch.onArt,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              _filling
                  ? '${thousands(r.tracks.length)} canciones · cargando más…'
                  : '${thousands(r.tracks.length)} canciones',
              style: const TextStyle(
                color: Swatch.onArt,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                // Principal = relleno (Reproducir); secundario = contorno.
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () => _play(0),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Reproducir'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  onPressed: _shuffle,
                  icon: const Icon(Icons.shuffle_rounded),
                  label: const Text('Aleatorio'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const SkeletonList();
    final r = _radio;
    if (r != null) return _radioView(r);
    if (_message != null) {
      return StateMessage(
        icon: _isError ? Icons.cloud_off_rounded : Icons.person_search_rounded,
        title: _isError ? 'Algo salió mal' : 'Artista no encontrado',
        message: _message!,
        actionLabel: _isError ? 'Reintentar' : null,
        onAction: _isError ? _create : null,
        isError: _isError,
      );
    }
    return _intro();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            // Abierto desde un artista: el buscador sobra (el título ya
            // dice de quién es el mix).
            if (widget.artist == null)
              AppSearchField(
                controller: _controller,
                hint: 'Artista, ej: ${_repo.exampleArtist}',
                icon: Icons.person_search_rounded,
                onSubmit: _create,
              ),
            const SizedBox(height: 4),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: KeyedSubtree(
                  key: ValueKey<String>(
                      '$_loading-${_radio?.artistName}-$_message'),
                  child: _body(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
