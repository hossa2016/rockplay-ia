import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'offline_viewmodel.dart';

import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/add_to_playlist.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/mini_player.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../../core/app_navigator.dart';
import '../../core/back_handle.dart';
import '../../core/format.dart';
import '../../widgets/liquid_glass.dart';

part 'widgets/offline_actions.dart';
part 'widgets/offline_widgets.dart';

/// «Descargadas» (de internet) o «Mis MP3» (archivos propios). Con
/// [embedded] va dentro de una pestaña de Mi música (sin barra propia).
class OfflineScreen extends ConsumerStatefulWidget {
  final bool mp3;
  final bool embedded;

  /// Si viene, la pantalla madre le pasa el «Atrás» del sistema.
  final BackHandle? back;
  const OfflineScreen(
      {super.key, this.mp3 = false, this.embedded = false, this.back});
  @override
  ConsumerState<OfflineScreen> createState() => OfflineScreenState();
}

class OfflineScreenState extends ConsumerState<OfflineScreen>
    with AutomaticKeepAliveClientMixin {
  OfflineViewModel get _vm =>
      ref.read(offlineViewModelProvider(widget.mp3).notifier);
  OfflineState get _st => ref.read(offlineViewModelProvider(widget.mp3));
  int get _sort => _st.sort;
  OfflineGroup get _group => _st.group;
  String? get _open => _st.open;
  String get _openLabel => _st.openLabel;
  String get _q => _st.query;
  bool get _importing => _st.importing;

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
      });
      _vm.setQuery('');
      return true;
    }
    if (_open == null) return false;
    _vm.closeGroup();
    return true;
  }

  final TextEditingController _qc = TextEditingController();
  final ScrollController _sc = ScrollController();
  final GlobalKey _headKey = GlobalKey();

  /// Letra del índice mientras se arrastra (solo se redibuja la burbuja).
  final ValueNotifier<String?> _bubble = ValueNotifier<String?>(null);

  /// Esconde la burbuja un momento después de soltar; se cancela al salir
  /// (antes un Future.delayed tocaba _bubble ya liberado).
  Timer? _bubbleHide;

  bool _searchOpen = false;

  /// Botones con menos relleno: «Reproducir» y «Aleatorio» caben enteros.
  static final ButtonStyle _compact = ButtonStyle(
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
    textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: AppType.bodySm, fontWeight: FontWeight.w700)),
    iconSize: const WidgetStatePropertyAll(18),
  );
  bool _justOpened = false;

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
  }

  /// Selector de archivos u hoja abiertos (evita abrir dos a la vez). Se
  /// libera siempre: antes, si una carga se trababa, «Agregar MP3» dejaba de
  /// responder hasta cerrar la app.
  bool _picking = false;

  void _setSort(int v) {
    _vm.setSort(v);
    if (_sc.hasClients) _sc.jumpTo(0);
  }

  Widget _body(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _vm.repo.revision,
      builder: (context, _, __) {
        final all = _vm.all;
        if (_vm.showGroups) return _groupList();
        final items = _vm.items();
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
                  onPressed: _vm.closeGroup,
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
                  onPressed: () {
                    setState(() {
                      _searchOpen = !_searchOpen;
                      _justOpened = _searchOpen;
                      if (!_searchOpen) _qc.clear();
                    });
                    if (!_searchOpen) _vm.setQuery('');
                  },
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
            valueListenable: _vm.repo.progress,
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
                onChanged: (v) {
                  _justOpened = false;
                  _vm.setQuery(v);
                },
                decoration: InputDecoration(
                  hintText:
                      'Buscar en ${widget.mp3 ? 'mis MP3' : 'descargadas'}',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Borrar búsqueda',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _qc.clear();
                            _vm.setQuery('');
                          }),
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
            _index([for (final o in items) _vm.letterOf(o)], (i) {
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
    ref.watch(offlineViewModelProvider(widget.mp3));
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
