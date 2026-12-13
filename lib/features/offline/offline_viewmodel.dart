import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/downloads_repository.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/text_norm.dart';

export '../../data/repositories/downloads_repository.dart'
    show DownloadsRepository, OfflineEntry;

/// Cómo agrupar: canciones sueltas, por artista, por año o por álbum.
enum OfflineGroup { none, artist, year, album }

/// Foto de «Descargadas» o «Mis MP3».
class OfflineState {
  /// Sube cuando se agrega o borra algo.
  final int rev;

  /// 0 recientes, 1 A-Z, 2 artista, 3 álbum.
  final int sort;
  final OfflineGroup group;

  /// Grupo abierto (un artista, álbum o año) y su nombre.
  final String? open;
  final String openLabel;
  final String query;

  /// Filas borradas que esperan el «Deshacer».
  final Set<String> pending;
  final bool importing;

  const OfflineState({
    this.rev = 0,
    this.sort = 0,
    this.group = OfflineGroup.none,
    this.open,
    this.openLabel = '',
    this.query = '',
    this.pending = const {},
    this.importing = false,
  });

  OfflineState copyWith({
    int? rev,
    int? sort,
    OfflineGroup? group,
    String? Function()? open,
    String? openLabel,
    String? query,
    Set<String>? pending,
    bool? importing,
  }) =>
      OfflineState(
        rev: rev ?? this.rev,
        sort: sort ?? this.sort,
        group: group ?? this.group,
        open: open != null ? open() : this.open,
        openLabel: openLabel ?? this.openLabel,
        query: query ?? this.query,
        pending: pending ?? this.pending,
        importing: importing ?? this.importing,
      );
}

/// Una fila de la lista de grupos (artista, álbum o año).
class OfflineGroupRow {
  final String key;
  final String label;

  /// Lo que va en el círculo: inicial o «'94».
  final String badge;
  final int count;

  /// Canción con portada (solo por álbum).
  final Song? cover;
  const OfflineGroupRow(this.key, this.label, this.badge, this.count, this.cover);
}

/// Resultado de cargar MP3.
typedef ImportResult = ({int added, int failed});

/// ViewModel de «Descargadas» (mp3 = false) o «Mis MP3» (mp3 = true).
class OfflineViewModel extends Notifier<OfflineState> {
  OfflineViewModel(this.mp3);
  final bool mp3;

  /// Se guarda al crear: sigue sirviendo si la pantalla se cierra a mitad
  /// de una carga.
  late DownloadsRepository _repo;
  DownloadsRepository get repo => _repo;

  static const List<String> sortNames = [
    'Recientes',
    'Título (A-Z)',
    'Artista',
    'Álbum',
  ];

  @override
  OfflineState build() {
    final r = _repo = ref.watch(downloadsRepositoryProvider);
    void changed() => state = state.copyWith(rev: r.revision.value);
    r.revision.addListener(changed);
    ref.onDispose(() => r.revision.removeListener(changed));
    unawaited(r.load());
    unawaited(r.sortOf(mp3: mp3).then((v) {
      if (ref.mounted && v != state.sort) state = state.copyWith(sort: v);
    }));
    return OfflineState(rev: r.revision.value);
  }

  // ---- Datos ----

  List<OfflineEntry> get all => repo.itemsOf(mp3: mp3);
  int get totalBytes => repo.totalBytesOf(mp3: mp3);
  int get sharedCount => repo.sharedCount(mp3: mp3);
  bool get generalMode => repo.generalMode;

  /// Con grupos y sin artista abierto ni búsqueda se ve la lista de grupos.
  bool get showGroups =>
      state.group != OfflineGroup.none &&
      state.open == null &&
      state.query.trim().isEmpty;

  static String norm(String s) => TextNorm.fold(s);

  /// Sin «the/los/las/el/la» al inicio: «The Beatles» va con la B.
  static String normName(String s) => norm(
      s.toLowerCase().replaceFirst(RegExp(r'^(the|los|las|el|la)\s+'), ''));

  static String first(String s) {
    final t = norm(s);
    if (t.isEmpty) return '#';
    final c = t[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }

  static final RegExp _yearEnd = RegExp(r'\((\d{4})\)\s*$');
  static String yearOf(Song s) => _yearEnd.firstMatch(s.title)?.group(1) ?? '';

  /// Clave del grupo de una canción (artista, año o álbum).
  String groupKey(Song s) {
    switch (state.group) {
      case OfflineGroup.year:
        return yearOf(s);
      case OfflineGroup.album:
        // Álbum + artista: los «Grandes éxitos» de cada banda van aparte.
        return s.album.trim().isEmpty
            ? ''
            : '${norm(s.album)}|${normName(s.artist)}';
      default:
        return normName(s.artist);
    }
  }

  /// Letra del índice de una fila según el orden.
  String letterOf(OfflineEntry o) {
    switch (state.sort) {
      case 2:
        return first(o.song.artist);
      case 3:
        // Sin álbum: van al final, bajo «#».
        return o.song.album.isEmpty ? '#' : first(o.song.album);
      default:
        return first(o.song.title);
    }
  }

  // Orden guardado: no se vuelve a calcular en cada redibujo.
  String _cacheKey = '';
  List<OfflineEntry> _cache = const [];

  /// Canciones que se ven: sin las borradas, del grupo abierto, con la
  /// búsqueda y en el orden elegido.
  List<OfflineEntry> items() {
    final s = state;
    final q = norm(s.query);
    final key =
        '${s.rev}|${s.sort}|$q|${s.group}|${s.open}|${repo.generalMode}|${s.pending.length}';
    if (key == _cacheKey) return _cache;
    var l = [
      for (final o in all)
        if (!s.pending.contains(o.path)) o
    ];
    if (s.open != null) {
      l = [
        for (final o in l)
          if (groupKey(o.song) == s.open) o
      ];
    }
    if (q.isNotEmpty) {
      l = [
        for (final o in l)
          if (norm('${o.song.title} ${o.song.artist} ${o.song.album}')
              .contains(q))
            o
      ];
    }
    if (s.sort != 0) {
      String k(OfflineEntry o) {
        final t = norm(o.song.title);
        switch (s.sort) {
          case 2:
            return '${norm(o.song.artist)}|$t';
          case 3:
            return o.song.album.isEmpty ? '￿|$t' : '${norm(o.song.album)}|$t';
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

  /// Lista de artistas, álbumes o años («AC/DC» y «Ac/Dc» son el mismo).
  List<OfflineGroupRow> groups() {
    final byYear = state.group == OfflineGroup.year;
    final byAlbum = state.group == OfflineGroup.album;
    final count = <String, int>{};
    final shown = <String, String>{};
    final cover = <String, Song>{};
    for (final o in all) {
      final k = groupKey(o.song);
      count[k] = (count[k] ?? 0) + 1;
      shown.putIfAbsent(
          k,
          () => byYear
              ? k
              : (byAlbum
                  ? '${o.song.album} — ${o.song.artist}'
                  : o.song.artist));
      if (byAlbum && !cover.containsKey(k) && o.song.image.isNotEmpty) {
        cover[k] = o.song;
      }
    }
    final names = count.keys.toList()
      ..sort(byYear
          ? (a, b) =>
              (a.isEmpty ? '9999' : a).compareTo(b.isEmpty ? '9999' : b)
          : (a, b) => (a.isEmpty ? '￿' : a)
              .compareTo(b.isEmpty ? '￿' : b));
    return [
      for (final n in names)
        OfflineGroupRow(
          n,
          n.isEmpty
              ? (byYear ? 'Sin año' : (byAlbum ? 'Sin álbum' : 'Sin artista'))
              : shown[n] ?? n,
          byYear ? (n.isEmpty ? '?' : "'${n.substring(2)}") : first(shown[n] ?? n),
          count[n]!,
          cover[n],
        ),
    ];
  }

  // ---- Vista ----

  void setSort(int v) {
    state = state.copyWith(sort: v);
    unawaited(repo.setSort(mp3: mp3, sort: v));
  }

  void setGroup(OfflineGroup g) =>
      state = state.copyWith(group: g, open: () => null);

  void openGroup(String key, String label) =>
      state = state.copyWith(open: () => key, openLabel: label);

  void closeGroup() => state = state.copyWith(open: () => null);

  void setQuery(String q) => state = state.copyWith(query: q);

  // ---- Acciones ----

  /// Copia archivos del teléfono a «Mis MP3» y, si se eligió, a una lista.
  /// Un archivo dañado no frena a los demás.
  Future<ImportResult> importFiles(
      List<(String path, String name)> files, String? listId) async {
    if (ref.mounted) state = state.copyWith(importing: true);
    final songs = <Song>[];
    var failed = 0;
    try {
      for (final f in files) {
        try {
          songs.add(await repo.importFile(f.$1, f.$2));
        } catch (e) {
          failed++;
          AppLog.w('offline_screen', e);
        }
      }
      if (listId != null && songs.isNotEmpty) {
        await repo.addToList(listId, songs);
      }
      AppLog.i('mp3', 'Cargadas ${songs.length}, fallaron $failed');
    } finally {
      if (ref.mounted) state = state.copyWith(importing: false);
    }
    return (added: songs.length, failed: failed);
  }

  /// Los MP3 que ya tienes van a una lista; devuelve cuántas eran nuevas.
  Future<int> addAllTo(String listId, List<Song> songs) =>
      repo.addToList(listId, songs);

  /// Borrar deslizando: se esconde ya; el archivo se borra con [confirmDelete]
  /// o vuelve con [undoDelete].
  void hide(OfflineEntry o) =>
      state = state.copyWith(pending: {...state.pending, o.path});

  void undoDelete(OfflineEntry o) {
    if (ref.mounted) {
      state = state.copyWith(pending: {...state.pending}..remove(o.path));
    }
  }

  Future<void> confirmDelete(OfflineEntry o) => deleteLater(o)();

  /// Prepara el borrado ahora (sirve aunque luego se cierre la pantalla).
  Future<void> Function() deleteLater(OfflineEntry o) {
    final r = repo;
    return () async {
      try {
        await r.remove(o.song);
      } finally {
        undoDelete(o);
      }
    };
  }

  /// Registro de lo que pasa al cargar MP3.
  void log(String msg) => AppLog.i('mp3', msg);
  void warn(Object e) => AppLog.w('offline_screen', e);

  Future<void> clear() => repo.clear(mp3: mp3);
  Future<void> claimShared() => repo.claimShared(mp3: mp3);
}

/// Uno por lista: «Descargadas» (false) y «Mis MP3» (true).
final offlineViewModelProvider = NotifierProvider.autoDispose
    .family<OfflineViewModel, OfflineState, bool>(OfflineViewModel.new);
