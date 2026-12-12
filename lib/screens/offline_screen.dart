import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/block_service.dart';
import '../services/app_log.dart';
import '../services/download_service.dart';
import '../services/music_mode.dart';
import '../services/playlist_service.dart';
import '../services/prefs.dart';
import '../theme/app_theme.dart';
import '../widgets/add_to_playlist.dart';
import '../widgets/cover_art.dart';
import '../widgets/mini_player.dart';
import '../services/playback_ui.dart';
import '../widgets/music_card.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';
import '../core/app_navigator.dart';
import '../core/back_handle.dart';
import '../core/format.dart';

part 'offline/offline_actions.dart';
part 'offline/offline_widgets.dart';

/// «Descargadas» (de internet) o «Mis MP3» (archivos propios). Con
/// [embedded] va dentro de una pestaña de Mi música (sin barra propia).
class OfflineScreen extends StatefulWidget {
  final bool mp3;
  final bool embedded;

  /// Si viene, la pantalla madre le pasa el «Atrás» del sistema.
  final BackHandle? back;
  const OfflineScreen(
      {super.key, this.mp3 = false, this.embedded = false, this.back});
  @override
  State<OfflineScreen> createState() => OfflineScreenState();
}

/// Cómo agrupar: canciones sueltas, por artista o por año.
enum _Group { none, artist, year, album }

class OfflineScreenState extends State<OfflineScreen>
    with AutomaticKeepAliveClientMixin {
  /// setState para las extensiones de offline/ (no pueden llamarlo directo).
  void _rebuild(VoidCallback f) => setState(f);

  // En una pestaña conserva el artista abierto, la búsqueda y la posición.
  @override
  bool get wantKeepAlive => widget.embedded;

  /// Atrás del sistema: cierra primero el buscador y luego el artista,
  /// álbum o año abierto.
  bool handleBack() {
    if (_searchOpen) {
      setState(() {
        _searchOpen = false;
        _qc.clear();
        _q = '';
      });
      return true;
    }
    if (_open == null) return false;
    setState(() => _open = null);
    return true;
  }

  /// Clave del grupo de una canción (artista, año o álbum).
  String _groupKey(Song s) {
    switch (_group) {
      case _Group.year:
        return _yearOf(s);
      case _Group.album:
        // Álbum + artista: los «Grandes éxitos» de cada banda van aparte.
        return s.album.trim().isEmpty
            ? ''
            : '${BlockService.norm(s.album)}|${BlockService.normName(s.artist)}';
      default:
        return BlockService.normName(s.artist);
    }
  }

  final DownloadService _dl = DownloadService.instance;
  bool _importing = false;
  final TextEditingController _qc = TextEditingController();
  String _q = '';
  final ScrollController _sc = ScrollController();
  final GlobalKey _headKey = GlobalKey();

  /// 0 recientes, 1 A-Z, 2 artista, 3 álbum.
  int _sort = 0;
  _Group _group = _Group.none;

  /// Grupo abierto (un artista o un año).
  String? _open;
  String _openLabel = '';

  /// Letra del índice mientras se arrastra (solo se redibuja la burbuja).
  final ValueNotifier<String?> _bubble = ValueNotifier<String?>(null);

  /// Esconde la burbuja un momento después de soltar; se cancela al salir
  /// (antes un Future.delayed tocaba _bubble ya liberado).
  Timer? _bubbleHide;

  /// Filas borradas que esperan el «Deshacer».
  final Set<String> _pendingDel = <String>{};
  bool _searchOpen = false;

  /// Botones con menos relleno: «Reproducir» y «Aleatorio» caben enteros.
  static final ButtonStyle _compact = ButtonStyle(
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
    textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
    iconSize: const WidgetStatePropertyAll(18),
  );
  bool _justOpened = false;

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
    widget.back?.detach(handleBack);
    _bubbleHide?.cancel();
    _bubble.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    widget.back?.attach(handleBack);
    _dl.load();
    Prefs.get().then((p) {
      final v = p.getInt(_sortKey) ?? 0;
      if (mounted && v != _sort) setState(() => _sort = v);
    });
  }

  /// Selector de archivos u hoja abiertos (evita abrir dos a la vez). Se
  /// libera siempre: antes, si una carga se trababa, «Agregar MP3» dejaba de
  /// responder hasta cerrar la app.
  bool _picking = false;

  void _setSort(int v) {
    setState(() => _sort = v);
    Prefs.get().then((p) => p.setInt(_sortKey, v));
    if (_sc.hasClients) _sc.jumpTo(0);
  }

  static String _first(String s) {
    final t = BlockService.norm(s);
    if (t.isEmpty) return '#';
    final c = t[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }

  static final RegExp _yearEnd = RegExp(r'\((\d{4})\)\s*$');
  static String _yearOf(Song s) => _yearEnd.firstMatch(s.title)?.group(1) ?? '';

  String _letterOf(OfflineEntry o) {
    switch (_sort) {
      case 2:
        return _first(o.song.artist);
      case 3:
        // Sin álbum: van al final, bajo «#».
        return o.song.album.isEmpty ? '#' : _first(o.song.album);
      default:
        return _first(o.song.title);
    }
  }

  // Orden guardado: no se vuelve a calcular en cada redibujo.
  String _cacheKey = '';
  List<OfflineEntry> _cache = const [];

  List<OfflineEntry> _items(List<OfflineEntry> all) {
    final q = BlockService.norm(_q);
    final key =
        '${_dl.revision.value}|$_sort|$q|$_group|$_open|${MusicModeService.mode.value}|${_pendingDel.length}';
    if (key == _cacheKey) return _cache;
    var l = [
      for (final o in all)
        if (!_pendingDel.contains(o.path)) o
    ];
    if (_open != null) {
      l = [
        for (final o in l)
          if (_groupKey(o.song) == _open)
            o
      ];
    }
    if (q.isNotEmpty) {
      l = [
        for (final o in l)
          if (BlockService.norm(
                  '${o.song.title} ${o.song.artist} ${o.song.album}')
              .contains(q))
            o
      ];
    }
    if (_sort != 0) {
      String k(OfflineEntry o) {
        final t = BlockService.norm(o.song.title);
        switch (_sort) {
          case 2:
            return '${BlockService.norm(o.song.artist)}|$t';
          case 3:
            return o.song.album.isEmpty
                ? '￿|$t'
                : '${BlockService.norm(o.song.album)}|$t';
          default:
            return t;
        }
      }

      final keyed = [for (final o in l) (k(o), o)]
        ..sort((a, b) => a.$1.compareTo(b.$1));
      l = [for (final e in keyed) e.$2];
    }
    _cacheKey = key;
    _cache = l;
    return l;
  }

  Widget _body(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _dl.revision,
      builder: (context, _, __) {
        final all = _dl.itemsOf(mp3: widget.mp3);
        if (_group != _Group.none && _open == null && _q.trim().isEmpty) {
          return _groupList(all);
        }
        final items = _items(all);
        final songs = [for (final o in items) o.song];
        final src = widget.mp3 ? 'Mis MP3' : 'Descargadas';
        final showIndex =
            items.length > 50 && _sort != 0 && _q.trim().isEmpty;
        final head = Column(key: _headKey, children: [
          if (_open != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Volver',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => setState(() => _open = null),
                ),
                Expanded(
                  child: Text(
                    '$_openLabel · ${thousands(items.length)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ]),
            ),
          // Todo en una fila (antes 3 franjas antes de la primera canción).
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 8),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: _compact,
                  onPressed: songs.isEmpty
                      ? null
                      : () => playSongs(context, songs, 0, source: src),
                  icon: const Icon(Icons.play_arrow_rounded),
                  // Con letra grande se achica en vez de cortarse («Repr…»).
                  label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Reproducir', maxLines: 1)),
                ),
              ),
              const SizedBox(width: 8),
              // Mismo tamaño que Reproducir: con miles de canciones es lo
              // que más se usa.
              Expanded(
                child: FilledButton.tonalIcon(
                  style: _compact,
                  onPressed: songs.isEmpty
                      ? null
                      : () => playSongs(
                          context, List<Song>.of(songs)..shuffle(), 0,
                          source: src),
                  icon: const Icon(Icons.shuffle_rounded),
                  // Con letra grande se achica en vez de cortarse («Repr…»).
                  label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Aleatorio', maxLines: 1)),
                ),
              ),
              if (all.length > 20)
                IconButton(
                  tooltip: 'Buscar',
                  isSelected: _searchOpen,
                  onPressed: () => setState(() {
                    _searchOpen = !_searchOpen;
                    _justOpened = _searchOpen;
                    if (!_searchOpen) {
                      _qc.clear();
                      _q = '';
                    }
                  }),
                  icon: const Icon(Icons.search_rounded),
                  selectedIcon: Icon(Icons.search_off_rounded,
                      color: context.palette.amber),
                ),
              if (widget.embedded) _menu(),
            ]),
          ),
          if (_importing)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: LinearProgressIndicator(),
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
                            style: TextStyle(color: context.palette.amber)),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                            value: p.values.reduce((a, b) => a + b) / p.length),
                      ],
                    ),
                  ),
          ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                // El teclado sale solo al abrir la lupa, no en cada redibujo.
                autofocus: _justOpened,
                controller: _qc,
                onChanged: (v) => setState(() {
                  _q = v;
                  _justOpened = false;
                }),
                decoration: InputDecoration(
                  hintText:
                      'Buscar en ${widget.mp3 ? 'mis MP3' : 'descargadas'}',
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
              title: _q.isNotEmpty
                  ? 'Nada con «$_q»'
                  : (widget.mp3
                      ? 'Aún no agregas MP3'
                      : 'Nada descargado todavía'),
              message: _q.isNotEmpty
                  ? 'Prueba con otra palabra.'
                  : widget.mp3
                      ? 'Toca ⋮ › Agregar MP3 y elige canciones de tu teléfono. Si se llaman «Artista - Título.mp3», la app separa el nombre sola.'
                      : 'Toca «Descargar» en el menú ⋮ de una canción, o enciende «Guardar lo que escucho» en Ajustes.',
              actionLabel: widget.mp3 && _q.isEmpty ? 'Agregar MP3' : null,
              onAction: widget.mp3 && _q.isEmpty ? _import : null,
            ),
        ]);
        Widget row(int i) {
          final o = items[i];
          final card = MusicCard(
            song: o.song,
            onTap: () => playSongs(context, songs, i, source: src),
          );
          // En la pestaña, deslizar es para cambiar de pestaña: borrar va
          // en el menú ⋮ de la canción.
          if (widget.embedded) return card;
          return Dismissible(
            key: ValueKey(o.path),
            direction: DismissDirection.endToStart,
            background: Container(
              color: context.palette.red.withValues(alpha: 0.33),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              child: const Icon(Icons.delete_outline_rounded),
            ),
            onDismissed: (_) => _swipeDelete(o),
            child: MusicCard(
              song: o.song,
              onTap: () => playSongs(context, songs, i, source: src),
            ),
          );
        }

        // Filas de igual alto: solo se dibujan las que se ven y el índice
        // de letras salta directo.
        final list = CustomScrollView(
          controller: _sc,
          slivers: [
            SliverToBoxAdapter(child: head),
            if (items.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 24),
                sliver: SliverPrototypeExtentList(
                  prototypeItem:
                      MusicCard(song: items[0].song, onTap: () {}),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => row(i),
                    childCount: items.length,
                  ),
                ),
              ),
          ],
        );
        if (!showIndex) return list;
        // El índice va en su propia columna: no tapa ningún botón.
        return Stack(children: [
          Row(children: [
            Expanded(child: list),
            _index([for (final o in items) _letterOf(o)], (i) {
              if (!_sc.hasClients) return;
              final pos = _sc.position;
              final hb =
                  _headKey.currentContext?.findRenderObject() as RenderBox?;
              final h = hb?.size.height ?? 0;
              final rowH =
                  (pos.maxScrollExtent + pos.viewportDimension - h - 24) /
                      items.length;
              if (rowH <= 0) return;
              _sc.jumpTo((h + i * rowH).clamp(0.0, pos.maxScrollExtent));
            }),
          ]),
          _bubbleView(),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // En una pestaña, el atrás lo maneja la pantalla principal (handleBack).
    if (widget.embedded) return _body(context);
    // Atrás del sistema dentro de un artista/año: vuelve a la lista de
    // grupos en vez de cerrar todo.
    final body = PopScope(
      canPop: _open == null && !_searchOpen,
      onPopInvokedWithResult: (did, _) {
        if (!did) handleBack();
      },
      child: _body(context),
    );
    return Scaffold(
      appBar: AppBar(
        title: AppTitle(widget.mp3 ? 'Mis MP3' : 'Descargadas'),
        actions: [_menu()],
      ),
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
      body: body,
    );
  }
}
