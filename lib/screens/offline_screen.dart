import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/download_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/music_card.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';
import '../services/music_mode.dart';
import '../services/block_service.dart';
import '../services/prefs.dart';

/// «Descargadas» (de internet) o «Mis MP3» (archivos propios).
class OfflineScreen extends StatefulWidget {
  final bool mp3;
  const OfflineScreen({super.key, this.mp3 = false});
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  final DownloadService _dl = DownloadService.instance;
  bool _importing = false;
  final TextEditingController _qc = TextEditingController();
  String _q = '';
  final ScrollController _sc = ScrollController();
  final GlobalKey _headKey = GlobalKey();

  /// 0 recientes, 1 A-Z, 2 artista, 3 álbum.
  int _sort = 0;
  /// Vista de artistas (carpetas) y artista elegido.
  bool _byArtist = false;
  String? _artist;
  String? _jumpLetter;

  static const List<String> _sortNames = [
    'Recientes',
    'Título (A-Z)',
    'Artista',
    'Álbum',
  ];
  String get _sortKey => 'offline_sort_${widget.mp3 ? 'mp3' : 'web'}';

  @override
  void dispose() {
    _qc.dispose();
    _sc.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _dl.load();
    Prefs.get().then((p) {
      final v = p.getInt(_sortKey) ?? 0;
      if (mounted && v != _sort) setState(() => _sort = v);
    });
  }

  String _mb(int b) => '${(b / (1024 * 1024)).toStringAsFixed(b > 100 * 1024 * 1024 ? 0 : 1)} MB';

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.audio, allowMultiple: true);
      if (r != null) {
        var n = 0;
        for (final f in r.files) {
          if (f.path == null) continue;
          await _dl.importFile(f.path!, f.name);
          n++;
        }
        if (mounted && n > 0) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(n == 1 ? 'Se agregó 1 canción.' : 'Se agregaron $n canciones.')));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No pude abrir esos archivos.')));
      }
    }
    if (mounted) setState(() => _importing = false);
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar todo lo guardado?'),
        content: const Text('Se liberará el espacio. Tus favoritos y listas no se tocan.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Borrar', style: TextStyle(color: AppColors.redText))),
        ],
      ),
    );
    if (ok == true) await _dl.clear(mp3: widget.mp3);
  }

  Future<void> _claim(int n) async {
    final here = MusicModeService.general ? 'Pulso' : 'RockPlay IA';
    final other = MusicModeService.general ? 'RockPlay IA' : 'Pulso';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Dejar $n solo en $here?'),
        content: Text(
            'Son canciones guardadas antes de separar por modo; hoy se ven en los dos. Dejarán de verse en $other. No se borra nada.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Dejar aquí')),
        ],
      ),
    );
    if (ok == true) await _dl.claimShared(mp3: widget.mp3);
  }

  void _setSort(int v) {
    setState(() => _sort = v);
    Prefs.get().then((p) => p.setInt(_sortKey, v));
    if (_sc.hasClients) _sc.jumpTo(0);
  }

  static String _first(String s) {
    final t = s.trim();
    if (t.isEmpty) return '#';
    final c = BlockService.norm(t[0]).toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }

  String _letterOf(OfflineEntry o) => _first(
      _sort == 2 ? o.song.artist : (_sort == 3 && o.song.album.isNotEmpty ? o.song.album : o.song.title));

  List<OfflineEntry> _sorted(List<OfflineEntry> l) {
    if (_sort == 0) return l;
    String k(OfflineEntry o) {
      final t = BlockService.norm(o.song.title);
      switch (_sort) {
        case 2:
          return '${BlockService.norm(o.song.artist)}|$t';
        case 3:
          return '${BlockService.norm(o.song.album.isEmpty ? '~' : o.song.album)}|$t';
        default:
          return t;
      }
    }
    final keyed = [for (final o in l) (k(o), o)]
      ..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final e in keyed) e.$2];
  }

  /// Salta a la primera canción que empieza con [letter]. Las filas miden
  /// lo mismo, así que la posición se calcula sin dibujarlas todas.
  void _jump(String letter, List<OfflineEntry> items) {
    setState(() => _jumpLetter = letter);
    final i = items.indexWhere((o) => _letterOf(o).compareTo(letter) >= 0);
    if (i < 0 || !_sc.hasClients) return;
    final pos = _sc.position;
    final headBox = _headKey.currentContext?.findRenderObject() as RenderBox?;
    final head = headBox?.size.height ?? 0;
    final rowH = (pos.maxScrollExtent + pos.viewportDimension - head - 24) /
        items.length;
    if (rowH <= 0) return;
    _sc.jumpTo((head + i * rowH).clamp(0.0, pos.maxScrollExtent));
  }

  Widget _letters(List<OfflineEntry> items) {
    final present = <String>{for (final o in items) _letterOf(o)};
    final ls = [
      for (final c in '#ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))
        if (present.contains(c)) c
    ];
    if (ls.length < 3) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      void at(double y) {
        final i = (y / box.maxHeight * ls.length).floor().clamp(0, ls.length - 1);
        if (ls[i] != _jumpLetter) _jump(ls[i], items);
      }
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (d) => at(d.localPosition.dy),
        onVerticalDragUpdate: (d) => at(d.localPosition.dy),
        onVerticalDragEnd: (_) => setState(() => _jumpLetter = null),
        onTapDown: (d) => at(d.localPosition.dy),
        onTapUp: (_) => Future.delayed(const Duration(milliseconds: 500),
            () => mounted ? setState(() => _jumpLetter = null) : null),
        child: SizedBox(
          width: 28,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final c in ls)
                Text(c,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: c == _jumpLetter
                            ? AppColors.amber
                            : AppColors.textDim)),
            ],
          ),
        ),
      );
    });
  }

  Widget _menu() {
    return ValueListenableBuilder<int>(
      valueListenable: _dl.revision,
      builder: (context, _, __) {
        final shared = _dl.sharedCount(mp3: widget.mp3);
        // Todo lo que no se usa a diario va en un solo menú (antes «Borrar
        // todo» estaba a la vista junto a miles de canciones).
        return PopupMenuButton<String>(
          tooltip: 'Más opciones',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) {
            if (v == 'claim') _claim(shared);
            if (v == 'clear') _confirmClear();
          },
          itemBuilder: (_) => [
            if (shared > 0)
              PopupMenuItem(
                value: 'claim',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.drive_file_move_outline),
                  title: Text('Dejar $shared solo en este modo'),
                ),
              ),
            PopupMenuItem(
              value: 'clear',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_sweep_outlined,
                    color: AppColors.redText),
                title: Text('Borrar todo',
                    style: TextStyle(color: AppColors.redText)),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sortButton() {
    return PopupMenuButton<int>(
      tooltip: 'Ordenar',
      icon: const Icon(Icons.sort_rounded),
      onSelected: (v) {
        if (v == 9) {
          setState(() {
            _byArtist = !_byArtist;
            _artist = null;
          });
        } else {
          setState(() => _byArtist = false);
          _setSort(v);
        }
      },
      itemBuilder: (_) => [
        for (var i = 0; i < _sortNames.length; i++)
          CheckedPopupMenuItem(
              value: i,
              checked: !_byArtist && _sort == i,
              child: Text(_sortNames[i])),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
            value: 9, checked: _byArtist, child: const Text('Ver por artista')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: AppTitle(_artist ?? (widget.mp3 ? 'Mis MP3' : 'Descargadas')),
        leading: _artist == null
            ? null
            : IconButton(
                tooltip: 'Volver a artistas',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => setState(() {
                  _artist = null;
                  _byArtist = true;
                })),
        actions: [_sortButton(), _menu()],
      ),
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
      body: ValueListenableBuilder<int>(
        valueListenable: _dl.revision,
        builder: (context, _, __) {
          final all = _dl.itemsOf(mp3: widget.mp3);
          final q = _q.trim().toLowerCase();
          // Vista por artista: lista de artistas con cuántas tienen.
          if (_byArtist && _artist == null && q.isEmpty) {
            final count = <String, int>{};
            for (final o in all) {
              count[o.song.artist] = (count[o.song.artist] ?? 0) + 1;
            }
            final names = count.keys.toList()
              ..sort((a, b) =>
                  BlockService.norm(a).compareTo(BlockService.norm(b)));
            return ListView.builder(
              itemCount: names.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text('${names.length} artistas',
                        style: TextStyle(
                            color: AppColors.textDim,
                            fontSize: AppType.caption)),
                  );
                }
                final n = names[i - 1];
                return ListTile(
                  minTileHeight: 56,
                  leading: const Icon(Icons.person_outline_rounded),
                  title: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text('${count[n]}',
                      style: TextStyle(color: AppColors.textDim)),
                  onTap: () => setState(() => _artist = n),
                );
              },
            );
          }
          final base = _artist == null
              ? all
              : [for (final o in all) if (o.song.artist == _artist) o];
          // Buscador: con miles de canciones hace falta encontrar rápido.
          final items = _sorted(q.isEmpty
              ? base
              : [
                  for (final o in base)
                    if ('${o.song.title} ${o.song.artist} ${o.song.album}'
                        .toLowerCase()
                        .contains(q))
                      o
                ]);
          final songs = [for (final o in items) o.song];
          final bytes = _dl.totalBytesOf(mp3: widget.mp3);
          final src = widget.mp3 ? 'Mis MP3' : 'Descargadas';
          final head = Column(key: _headKey, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  _artist != null
                      ? '${items.length} ${items.length == 1 ? 'canción' : 'canciones'}'
                      : '${all.length} ${all.length == 1 ? 'canción' : 'canciones'} · ${_mb(bytes)} · ${_byArtist ? 'por artista' : _sortNames[_sort].toLowerCase()}',
                  style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: songs.isEmpty
                          ? null
                          : () => playSongs(context, songs, 0, source: src),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Reproducir',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Aleatorio: toda la lista en desorden.
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: songs.isEmpty
                          ? null
                          : () => playSongs(
                              context, List<Song>.of(songs)..shuffle(), 0,
                              source: src),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Aleatorio',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (widget.mp3) ...[
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Agregar MP3',
                      onPressed: _importing ? null : _import,
                      icon: _importing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.add_rounded),
                    ),
                  ],
                ]),
              ),
              ValueListenableBuilder<Map<String, double>>(
                valueListenable: _dl.progress,
                builder: (context, p, _) => p.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                p.length == 1
                                    ? 'Descargando 1 canción…'
                                    : 'Descargando ${p.length} canciones…',
                                style: TextStyle(color: AppColors.amber)),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                                value: p.values.reduce((a, b) => a + b) / p.length),
                          ],
                        ),
                      ),
              ),
              if (all.length > 20)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _qc,
                    onChanged: (v) => setState(() => _q = v),
                    decoration: InputDecoration(
                      hintText: 'Buscar en ${widget.mp3 ? 'mis MP3' : 'descargadas'}',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Borrar búsqueda',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(() {
                                _qc.clear();
                                _q = '';
                              })),
                    ),
                  ),
                ),
              if (items.isEmpty)
                StateMessage(
                  icon: widget.mp3
                      ? Icons.library_music_outlined
                      : Icons.download_for_offline_outlined,
                  title: q.isNotEmpty
                      ? 'Nada con «$_q»'
                      : (widget.mp3 ? 'Aún no agregas MP3' : 'Nada descargado todavía'),
                  message: q.isNotEmpty
                      ? 'Prueba con otra palabra.'
                      : widget.mp3
                          ? 'Toca + y elige canciones de tu teléfono. Si se llaman «Artista - Título.mp3», la app separa el nombre sola.'
                          : 'Toca «Descargar» en el menú ⋮ de una canción, o enciende «Guardar lo que escucho» en Ajustes.',
                ),
          ]);
          Widget row(int i) {
            final o = items[i];
            return Dismissible(
              key: ValueKey(o.path),
              direction: DismissDirection.endToStart,
              background: Container(
                color: AppColors.red.withValues(alpha: 0.33),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 24),
                child: const Icon(Icons.delete_outline_rounded),
              ),
              onDismissed: (_) => _dl.remove(o.song),
              child: MusicCard(
                song: o.song,
                onTap: () => playSongs(context, songs, i, source: src),
                trailing: Text(_mb(o.bytes),
                    style: TextStyle(
                        color: AppColors.textFaint, fontSize: AppType.caption)),
              ),
            );
          }
          final showIndex = items.length > 50 && _sort != 0 && q.isEmpty;
          // Filas de igual alto: solo se dibujan las que se ven y el índice
          // de letras salta directo.
          final list = CustomScrollView(
            controller: _sc,
            slivers: [
              SliverToBoxAdapter(child: head),
              if (items.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.only(bottom: 24, right: showIndex ? 24 : 0),
                  sliver: SliverPrototypeExtentList(
                    prototypeItem: MusicCard(
                      song: items[0].song,
                      onTap: () {},
                      trailing: Text(_mb(items[0].bytes),
                          style: TextStyle(
                              color: AppColors.textFaint,
                              fontSize: AppType.caption)),
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => row(i),
                      childCount: items.length,
                    ),
                  ),
                ),
            ],
          );
          if (!showIndex) return list;
          return Stack(children: [
            list,
            Positioned(
              right: 0,
              top: 100,
              bottom: 8,
              child: _letters(items),
            ),
            if (_jumpLetter != null)
              Center(
                child: Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: AppColors.amber),
                  ),
                  child: Text(_jumpLetter!,
                      style: AppType.oswald(44)
                          .copyWith(color: AppColors.amber)),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
