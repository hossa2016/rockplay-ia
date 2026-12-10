import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app.dart';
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
import '../widgets/playback_ui.dart';
import '../widgets/music_card.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';

/// Tamaño legible: «850 MB», «7,4 GB».
String sizeLabel(int b) {
  const mb = 1024 * 1024;
  if (b >= 1000 * mb) {
    return '${(b / (1024 * mb)).toStringAsFixed(1).replaceAll('.', ',')} GB';
  }
  return '${(b / mb).toStringAsFixed(b > 100 * mb ? 0 : 1).replaceAll('.', ',')} MB';
}

/// Número con punto de miles: 1885 → «1.885».
String thousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// «Descargadas» (de internet) o «Mis MP3» (archivos propios). Con
/// [embedded] va dentro de una pestaña de Mi música (sin barra propia).
class OfflineScreen extends StatefulWidget {
  final bool mp3;
  final bool embedded;
  const OfflineScreen({super.key, this.mp3 = false, this.embedded = false});
  @override
  State<OfflineScreen> createState() => OfflineScreenState();
}

/// Cómo agrupar: canciones sueltas, por artista o por año.
enum _Group { none, artist, year, album }

class OfflineScreenState extends State<OfflineScreen>
    with AutomaticKeepAliveClientMixin {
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
    _bubbleHide?.cancel();
    _bubble.dispose();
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

  /// Selector de archivos u hoja abiertos (evita abrir dos a la vez). Se
  /// libera siempre: antes, si una carga se trababa, «Agregar MP3» dejaba de
  /// responder hasta cerrar la app.
  bool _picking = false;

  Future<void> _import() async {
    if (_picking) return;
    _picking = true;
    List<PlatformFile> files;
    ImportTarget? target;
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.audio, allowMultiple: true);
      files = [
        for (final f in r?.files ?? const <PlatformFile>[])
          if (f.path != null) f
      ];
      final noPath = (r?.files.length ?? 0) - files.length;
      AppLog.i('mp3', 'Elegidos ${r?.files.length ?? 0} archivos'
          '${noPath > 0 ? ' ($noPath sin ruta)' : ''}');
      if (files.isEmpty) {
        if (noPath > 0) _say('Android no me dio acceso a esos archivos. Prueba elegirlos desde «Archivos» o «Descargas».');
        return;
      }
      // Si Android recargó esta pantalla mientras elegías, la hoja se abre
      // igual (antes no aparecía y no se cargaba nada).
      final ctx = mounted ? context : RockPlayApp.navContext;
      if (ctx == null || !ctx.mounted) {
        AppLog.w('offline_screen', 'Sin pantalla para preguntar dónde guardar');
        return;
      }
      // Se pregunta antes de copiar: cancelar no carga nada.
      target = await pickImportTarget(ctx, files.length);
      AppLog.i('mp3', target == null
          ? 'Carga cancelada'
          : 'Guardar en ${target.list?.name ?? 'Mis MP3'}');
      if (target == null) return;
    } catch (e) {
      AppLog.w('offline_screen', e);
      _say('No pude abrir esos archivos.');
      return;
    } finally {
      _picking = false;
    }
    await _copy(files, target);
  }

  Future<void> _copy(List<PlatformFile> files, ImportTarget target) async {
    if (mounted) setState(() => _importing = true);
    try {
      final songs = <Song>[];
      var failed = 0;
      for (final f in files) {
        // Un archivo dañado no frena a los demás.
        try {
          songs.add(await _dl.importFile(f.path!, f.name));
        } catch (e) {
          failed++;
          AppLog.w('offline_screen', e);
        }
      }
      final list = target.list;
      if (list != null && songs.isNotEmpty) {
        await PlaylistService.instance.addMany(list.id, songs);
        PlaybackUi.instance.bumpLibrary();
      }
      AppLog.i('mp3', 'Cargadas ${songs.length}, fallaron $failed');
      final n = songs.length;
      final what = n == 1
          ? 'Se agregó 1 canción'
          : 'Se agregaron ${thousands(n)} canciones';
      final bad = failed == 0
          ? ''
          : (failed == 1
              ? ' 1 archivo no se pudo abrir.'
              : ' ${thousands(failed)} archivos no se pudieron abrir.');
      _say(n == 0
          ? 'No pude abrir esos archivos.'
          : (list == null ? '$what.' : '$what a «${list.name}».') + bad);
    } catch (e) {
      AppLog.w('offline_screen', e);
      _say('No pude abrir esos archivos.');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Los MP3 que ya tienes van a una lista (nueva o existente) sin volver a
  /// copiarlos.
  Future<void> _allToList() async {
    final songs = [for (final o in _dl.itemsOf(mp3: true)) o.song];
    if (songs.isEmpty) return;
    final target = await pickImportTarget(context, songs.length, existing: true);
    final list = target?.list;
    if (list == null) return;
    final n = await PlaylistService.instance.addMany(list.id, songs);
    PlaybackUi.instance.bumpLibrary();
    final rest = songs.length - n;
    _say(n == 0
        ? 'Ya estaban todas en «${list.name}».'
        : '${n == 1 ? 'Se agregó 1 canción' : 'Se agregaron ${thousands(n)} canciones'} a «${list.name}».'
            '${rest > 0 ? ' ${thousands(rest)} ya estaban.' : ''}');
  }

  void _say(String text) {
    final ctx = mounted ? context : RockPlayApp.navContext;
    if (ctx == null || !ctx.mounted) return;
    ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        SnackBar(persist: false, content: Text(text)));
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar todo lo guardado?'),
        content: const Text(
            'Se liberará el espacio. Tus favoritos y listas no se tocan.'),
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
        title: Text('¿Dejar ${thousands(n)} solo en $here?'),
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

  /// Borrar deslizando: se esconde ya, pero el archivo se borra solo si
  /// no se toca «Deshacer».
  void _swipeDelete(OfflineEntry o) {
    setState(() => _pendingDel.add(o.path));
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m
        .showSnackBar(SnackBar(
          persist: false,
          duration: const Duration(seconds: 5),
          content: Text('Se borrará «${o.song.title}».',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(label: 'Deshacer', onPressed: () {}),
        ))
        .closed
        .then((r) {
      if (r == SnackBarClosedReason.action) {
        if (mounted) setState(() => _pendingDel.remove(o.path));
      } else {
        _dl.remove(o.song).whenComplete(() => _pendingDel.remove(o.path));
      }
    });
  }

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
                              c == cur ? AppColors.amber : AppColors.textDim)),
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
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.amber),
                    ),
                    child: Text(c,
                        style:
                            AppType.oswald(44).copyWith(color: AppColors.amber)),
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
                      color: AppColors.textDim, fontSize: AppType.caption)),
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
                    Icon(Icons.delete_sweep_outlined, color: AppColors.redText),
                title: Text('Borrar todo',
                    style: TextStyle(color: AppColors.redText)),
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
      setState(() {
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
                  ? Icon(Icons.check_rounded, color: AppColors.amber)
                  : null,
              onTap: () => Navigator.pop(c, value),
            );
        Widget head(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(t,
                  style: AppType.overline.copyWith(color: AppColors.textDim)),
            );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                head('ORDENAR CANCIONES POR'),
                for (var i = 0; i < _sortNames.length; i++)
                  opt('$i', _sortNames[i], _sort == i),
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
      setState(() {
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
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(Icons.album_rounded,
                          color: AppColors.textDim),
                    ))
              : CircleAvatar(
            backgroundColor: AppColors.surfaceHigh,
            child: Text(
                byYear
                    ? (n.isEmpty ? '?' : "'${n.substring(2)}")
                    : _first(shown[n] ?? n),
                style: TextStyle(
                    color: AppColors.amber, fontWeight: FontWeight.w800)),
          ),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Padding(
            padding: EdgeInsets.only(right: byYear ? 0 : 20),
            child: Text(thousands(count[n]!),
                style: TextStyle(color: AppColors.textDim)),
          ),
          onTap: () {
            setState(() {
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
                  color: AppColors.textDim, fontSize: AppType.caption)),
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
            child: _index([for (final n in names) _first(n)], (i) {
              if (!_sc.hasClients) return;
              _sc.jumpTo((i * rowH).clamp(0.0, _sc.position.maxScrollExtent));
            }),
          ),
          _bubbleView(),
        ]),
      ),
    ]);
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
                      color: AppColors.amber),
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
                            style: TextStyle(color: AppColors.amber)),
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
              color: AppColors.red.withValues(alpha: 0.33),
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
