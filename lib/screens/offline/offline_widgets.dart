part of '../offline_screen.dart';

/// Piezas de la pantalla: índice de letras, menú, vistas y lista por grupos.
extension _OfflineWidgets on OfflineScreenState {
  /// Índice de letras a la derecha. [letters] da la letra de cada fila;
  /// [jump] mueve la lista a la fila i.
  Widget _index(List<String> letters, void Function(int) jump) {
    final present = <String>{...letters};
    final ls = [
      for (final c in '#ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))
        if (present.contains(c)) c
    ];
    if (ls.length < 3) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      void at(double y) {
        final i =
            (y / box.maxHeight * ls.length).floor().clamp(0, ls.length - 1);
        final c = ls[i];
        _bubbleHide?.cancel();
        if (c == _bubble.value) return;
        _bubble.value = c;
        final r = letters.indexWhere((x) => x == c);
        if (r >= 0) jump(r);
      }

      void end() {
        _bubbleHide?.cancel();
        _bubbleHide = Timer(
            const Duration(milliseconds: 400), () => _bubble.value = null);
      }
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (d) => at(d.localPosition.dy),
        onVerticalDragUpdate: (d) => at(d.localPosition.dy),
        onVerticalDragEnd: (_) => end(),
        onTapDown: (d) => at(d.localPosition.dy),
        onTapUp: (_) => end(),
        child: SizedBox(
          width: 28,
          child: ValueListenableBuilder<String?>(
            valueListenable: _bubble,
            builder: (context, cur, _) => Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final c in ls)
                  Text(c,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color:
                              c == cur ? context.palette.amber : context.palette.textDim)),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _bubbleView() => ValueListenableBuilder<String?>(
        valueListenable: _bubble,
        builder: (context, c, _) => c == null
            ? const SizedBox.shrink()
            : IgnorePointer(
                child: Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.palette.surfaceHigh,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: context.palette.amber),
                    ),
                    child: Text(c,
                        style:
                            context.type.oswald(44).copyWith(color: context.palette.amber)),
                  ),
                ),
              ),
      );

  Widget _menu() {
    return ValueListenableBuilder<int>(
      valueListenable: _dl.revision,
      builder: (context, _, __) {
        final shared = _dl.sharedCount(mp3: widget.mp3);
        // Lo que no se usa a diario va en un solo menú.
        return PopupMenuButton<String>(
          tooltip: 'Más opciones',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) {
            if (v == 'claim') {
              _claim(shared);
            } else if (v == 'view') {
              _viewSheet();
            } else if (v == 'clear') {
              _confirmClear();
            } else if (v == 'add') {
              _import();
            } else if (v == 'tolist') {
              _allToList();
            } else {
              _pickView(v);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              height: 36,
              child: Text(
                  '${thousands(_dl.itemsOf(mp3: widget.mp3).length)} canciones · ${sizeLabel(_dl.totalBytesOf(mp3: widget.mp3))}',
                  style: TextStyle(
                      color: context.palette.textDim, fontSize: AppType.caption)),
            ),
            const PopupMenuItem(
              value: 'view',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.sort_rounded),
                title: Text('Ordenar y agrupar…'),
              ),
            ),
            if (widget.mp3)
              const PopupMenuItem(
                value: 'add',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.add_rounded),
                  title: Text('Agregar MP3'),
                ),
              ),
            if (widget.mp3 && _dl.itemsOf(mp3: true).isNotEmpty)
              const PopupMenuItem(
                value: 'tolist',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.playlist_add_rounded),
                  title: Text('Guardar todas en una lista'),
                ),
              ),
            if (shared > 0)
              PopupMenuItem(
                value: 'claim',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.drive_file_move_outline),
                  title: Text('Dejar ${thousands(shared)} solo en este modo'),
                ),
              ),
            PopupMenuItem(
              value: 'clear',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading:
                    Icon(Icons.delete_sweep_outlined, color: context.palette.redText),
                title: Text('Borrar todo',
                    style: TextStyle(color: context.palette.redText)),
              ),
            ),
          ],
        );
      },
    );
  }

  void _pickView(String v) {
    const groups = {
      'artist': _Group.artist,
      'album': _Group.album,
      'year': _Group.year,
    };
    final g = groups[v];
    if (g != null) {
      _rebuild(() {
        _group = g;
        _open = null;
      });
      if (_sc.hasClients) _sc.jumpTo(0);
    } else {
      _setSort(int.parse(v));
    }
  }

  /// Ordenar y agrupar: una hoja aparte (el menú ⋮ queda corto).
  Future<void> _viewSheet() async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) {
        Widget opt(String value, String label, bool on) => ListTile(
              minTileHeight: 48,
              title: Text(label),
              trailing: on
                  ? Icon(Icons.check_rounded, color: context.palette.amber)
                  : null,
              onTap: () => Navigator.pop(c, value),
            );
        Widget head(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(t,
                  style: context.type.overline.copyWith(color: context.palette.textDim)),
            );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                head('ORDENAR CANCIONES POR'),
                for (var i = 0; i < OfflineScreenState._sortNames.length; i++)
                  opt('$i', OfflineScreenState._sortNames[i], _sort == i),
                head('AGRUPAR EN CARPETAS'),
                opt('none', 'Sin agrupar', _group == _Group.none),
                opt('artist', 'Por artista', _group == _Group.artist),
                opt('album', 'Por álbum', _group == _Group.album),
                opt('year', 'Por año', _group == _Group.year),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
    if (v == null || !mounted) return;
    if (v == 'none') {
      _rebuild(() {
        _group = _Group.none;
        _open = null;
      });
      return;
    }
    _pickView(v);
  }

  /// Lista de artistas o años, con inicial e índice de letras.
  Widget _groupList(List<OfflineEntry> all) {
    final byYear = _group == _Group.year;
    final byAlbum = _group == _Group.album;
    // «AC/DC» y «Ac/Dc» son el mismo artista.
    final count = <String, int>{};
    final shown = <String, String>{};
    final cover = <String, Song>{};
    for (final o in all) {
      final k = _groupKey(o.song);
      count[k] = (count[k] ?? 0) + 1;
      shown.putIfAbsent(
          k,
          () => byYear
              ? k
              : (byAlbum ? '${o.song.album} — ${o.song.artist}' : o.song.artist));
      if (byAlbum && !cover.containsKey(k) && o.song.image.isNotEmpty) {
        cover[k] = o.song;
      }
    }
    final names = count.keys.toList()
      ..sort(byYear
          ? (a, b) => (a.isEmpty ? '9999' : a).compareTo(b.isEmpty ? '9999' : b)
          : (a, b) => (a.isEmpty ? '\uffff' : a).compareTo(b.isEmpty ? '\uffff' : b));
    const rowH = 64.0;
    final list = ListView.builder(
      controller: _sc,
      itemExtent: rowH,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: names.length,
      itemBuilder: (context, i) {
        final n = names[i];
        final label = n.isEmpty
            ? (byYear ? 'Sin año' : (byAlbum ? 'Sin álbum' : 'Sin artista'))
            : shown[n] ?? n;
        return ListTile(
          minTileHeight: rowH,
          // Álbumes con su portada (sacada del MP3 o de internet).
          leading: byAlbum
              ? (cover[n] != null
                  ? SongCover(cover[n]!, size: 44, radius: 6)
                  : Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: context.palette.surfaceHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(Icons.album_rounded,
                          color: context.palette.textDim),
                    ))
              : CircleAvatar(
            backgroundColor: context.palette.surfaceHigh,
            child: Text(
                byYear
                    ? (n.isEmpty ? '?' : "'${n.substring(2)}")
                    : OfflineScreenState._first(shown[n] ?? n),
                style: TextStyle(
                    color: context.palette.amber, fontWeight: FontWeight.w800)),
          ),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Padding(
            padding: EdgeInsets.only(right: byYear ? 0 : 20),
            child: Text(thousands(count[n]!),
                style: TextStyle(color: context.palette.textDim)),
          ),
          onTap: () {
            _rebuild(() {
              _open = n;
              _openLabel = label;
            });
            if (_sc.hasClients) _sc.jumpTo(0);
          },
        );
      },
    );
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(children: [
        Expanded(
          child: Text(
              '${thousands(names.length)} ${byYear ? 'años' : (byAlbum ? 'álbumes' : 'artistas')}',
              style: TextStyle(
                  color: context.palette.textDim, fontSize: AppType.caption)),
        ),
        if (widget.embedded) _menu(),
      ]),
    );
    if (byYear || names.length < 30) {
      return Column(children: [head, Expanded(child: list)]);
    }
    return Column(children: [
      head,
      Expanded(
        child: Stack(children: [
          list,
          Positioned(
            right: 0,
            top: 8,
            bottom: 8,
            child: _index([for (final n in names) OfflineScreenState._first(n)], (i) {
              if (!_sc.hasClients) return;
              _sc.jumpTo((i * rowH).clamp(0.0, _sc.position.maxScrollExtent));
            }),
          ),
          _bubbleView(),
        ]),
      ),
    ]);
  }

}
