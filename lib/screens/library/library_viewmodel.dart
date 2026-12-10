import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/concert_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/assistant_service.dart';
import '../../services/energy_sort.dart';
import '../../services/import_service.dart';
import '../../services/music_mode.dart';
import '../../services/playlist_service.dart';
import '../../services/prefs.dart';

// ------------------------------------------------------------ Dependencias

/// Listas fijadas arriba (por modo).
class PinStore {
  const PinStore();
  String get _key => modeKey('pinned_lists_v1');
  Future<List<String>> load() async =>
      (await Prefs.get()).getStringList(_key) ?? const [];
  Future<void> save(List<String> ids) async =>
      (await Prefs.get()).setStringList(_key, ids);
}

final pinStoreProvider = Provider<PinStore>((ref) => const PinStore());

/// Arma una lista con el asistente (IA o reglas simples).
typedef AskAssistant = Future<AssistantResult> Function(String text);
final askAssistantProvider = Provider<AskAssistant>(
    (ref) => (t) => AssistantService.instance.ask(t, const []));

/// Lee una lista importada (enlace de YouTube o «Artista - Canción»).
final importParserProvider =
    Provider<Future<(String, List<Song>)> Function(String)>(
        (ref) => ImportService.parse);

/// Ordena por energía (BPM de Deezer); null si faltan datos.
typedef EnergySorter = Future<List<Song>?> Function(List<Song> songs,
    void Function(int done, int total) progress);
final energySorterProvider = Provider<EnergySorter>(
    (ref) => (s, p) => EnergySort.sort(s, progress: p));

/// Artistas que sigues (avisos de concierto).
final followedArtistsProvider = FutureProvider.autoDispose<List<String>>((ref) {
  ref.watch(libraryRevisionProvider);
  return ref.watch(concertRepositoryProvider).followed();
});

// ------------------------------------------------------------------- Datos

/// Lo guardado en Mi música del modo activo.
class LibraryData {
  final List<Song> favorites;
  final List<Song> history;

  /// Listas propias: las fijadas arriba, en el orden en que se fijaron.
  final List<Playlist> lists;
  final Set<String> pinned;

  /// Listas del otro modo (se pueden «traer»).
  final List<Playlist> others;

  /// Favoritas guardadas en el otro modo.
  final int otherFavorites;

  const LibraryData({
    this.favorites = const [],
    this.history = const [],
    this.lists = const [],
    this.pinned = const {},
    this.others = const [],
    this.otherFavorites = 0,
  });
}

/// Se vuelve a leer cuando cambia la biblioteca (`bumpLibrary`) o el modo.
/// Mientras recarga conserva lo anterior: la lista no parpadea.
final libraryDataProvider = FutureProvider.autoDispose<LibraryData>((ref) async {
  ref.watch(libraryRevisionProvider);
  ref.watch(musicModeProvider);
  final lib = ref.watch(libraryRepositoryProvider);
  final pl = ref.watch(playlistRepositoryProvider);
  final favs = await lib.favorites();
  final hist = await lib.history();
  final lists = await pl.all();
  final others = await pl.others();
  final otherFavs = await lib.otherModeFavoritesCount();
  final pins = await ref.watch(pinStoreProvider).load();
  return LibraryData(
    favorites: favs,
    history: hist,
    lists: LibraryLogic.orderLists(lists, pins),
    pinned: pins.toSet(),
    others: others,
    otherFavorites: otherFavs,
  );
}, retry: (_, __) => null); // Un error se muestra con «Reintentar».

// ------------------------------------------------------------------ Estado

/// Búsqueda y orden de una pestaña (Favoritos o Historial): lo que filtras
/// en una no aparece filtrado en la otra.
class SongTabFilter {
  final String query;

  /// 0 recientes, 1 A–Z, 2 artista.
  final int sort;

  /// Buscador abierto (escondido tras la lupa).
  final bool searchOpen;

  const SongTabFilter({this.query = '', this.sort = 0, this.searchOpen = false});

  bool get searching => searchOpen || query.isNotEmpty;

  SongTabFilter copyWith({String? query, int? sort, bool? searchOpen}) =>
      SongTabFilter(
        query: query ?? this.query,
        sort: sort ?? this.sort,
        searchOpen: searchOpen ?? this.searchOpen,
      );
}

/// Pestaña de canciones: favoritos o historial.
enum SongTab { favorites, history }

class LibraryFilters {
  final SongTabFilter favorites;
  final SongTabFilter history;
  const LibraryFilters(
      {this.favorites = const SongTabFilter(),
      this.history = const SongTabFilter()});

  SongTabFilter of(SongTab t) => t == SongTab.favorites ? favorites : history;

  LibraryFilters put(SongTab t, SongTabFilter f) => t == SongTab.favorites
      ? LibraryFilters(favorites: f, history: history)
      : LibraryFilters(favorites: favorites, history: f);
}

// --------------------------------------------------------------- ViewModel

/// Acciones de Mi música. Las que muestran un aviso devuelven su texto: la
/// pantalla decide cómo mostrarlo.
class LibraryViewModel extends Notifier<LibraryFilters> {
  @override
  LibraryFilters build() {
    ref.watch(musicModeProvider);
    return const LibraryFilters();
  }

  PlaylistRepository get _pl => ref.read(playlistRepositoryProvider);
  void _bump() => ref.read(libraryBumpProvider)();

  // ---- filtros de Favoritos / Historial
  void _edit(SongTab t, SongTabFilter Function(SongTabFilter) f) =>
      state = state.put(t, f(state.of(t)));

  void setQuery(SongTab t, String q) => _edit(t, (f) => f.copyWith(query: q));
  void setSort(SongTab t, int s) => _edit(t, (f) => f.copyWith(sort: s));

  /// Lupa: abre el buscador o lo cierra y borra el texto.
  void toggleSearch(SongTab t) => _edit(
      t,
      (f) => f.searching
          ? f.copyWith(searchOpen: false, query: '')
          : f.copyWith(searchOpen: true));
  void closeSearch(SongTab t) =>
      _edit(t, (f) => f.copyWith(searchOpen: false, query: ''));

  void reload() => ref.invalidate(libraryDataProvider);

  // ---- favoritos e historial
  Future<void> toggleFavorite(Song s) async {
    try {
      await ref.read(libraryRepositoryProvider).toggleFavorite(s);
    } catch (e) {
      AppLog.w('library_vm', e);
    }
    _bump();
  }

  Future<void> clearHistory() async {
    try {
      await ref.read(libraryRepositoryProvider).clearHistory();
    } catch (e) {
      AppLog.w('library_vm', e);
    }
    _bump();
  }

  // ---- listas
  Future<void> togglePin(Playlist p) async {
    final store = ref.read(pinStoreProvider);
    await store.save(LibraryLogic.togglePin(await store.load(), p.id));
    _bump();
  }

  Future<void> newList(String name) async {
    if (name.trim().isEmpty) return;
    await _pl.create(name);
    _bump();
  }

  Future<void> rename(Playlist p, String name) async {
    if (name.trim().isEmpty) return;
    await _pl.rename(p.id, name);
    _bump();
  }

  /// Mostrar en los dos modos o solo en este. Devuelve el aviso.
  Future<String> toggleBoth(Playlist p) async {
    await _pl.setBoth(p.id, !p.inBoth);
    _bump();
    return p.inBoth
        ? 'Ahora «${p.name}» solo se ve en este modo'
        : 'Ahora «${p.name}» se ve en los dos modos';
  }

  /// Trae una lista del otro modo (queda en los dos).
  Future<void> bringOther(Playlist p) async {
    await _pl.setBoth(p.id, true);
    _bump();
  }

  /// Borra la lista; devuelve cómo deshacerlo (null si no existía).
  Future<Future<void> Function()?> deleteList(Playlist p) async {
    final r = await _pl.delete(p.id);
    _bump();
    if (r == null) return null;
    return () async {
      await _pl.restore(r.$1, r.$2);
      _bump();
    };
  }

  Future<void> removeSong(Playlist p, Song s) async {
    await _pl.removeSong(p.id, s);
    _bump();
  }

  Future<String> sortByEnergy(
      Playlist p, void Function(String) progress) async {
    final sorted = await ref.read(energySorterProvider)(
        p.songs, (d, t) => progress('Midiendo la energía… $d de $t'));
    if (sorted == null) {
      return 'No encontré el ritmo de suficientes canciones para ordenarla.';
    }
    await _pl.setOrder(p.id, sorted);
    _bump();
    return 'Lista ordenada: sube la energía y luego baja.';
  }

  /// Importa un enlace de YouTube o texto «Artista - Canción».
  Future<String> importText(String text) async {
    try {
      final (name, songs) = await ref.read(importParserProvider)(text);
      if (songs.isEmpty) {
        return 'No encontré canciones en eso. Revisa el formato.';
      }
      final p = await _pl.create(name);
      final n = await _pl.addMany(p.id, songs);
      _bump();
      return 'Lista «$name» con $n canciones.';
    } catch (e) {
      AppLog.w('library_vm', e);
      return 'No se pudo importar (¿la lista es pública?).';
    }
  }

  /// Arma y guarda una lista con el asistente. [cancelled] se consulta al
  /// volver la respuesta: si el usuario canceló, no se guarda nada.
  /// Devuelve el aviso, o null si se canceló.
  Future<String?> aiList(String ask, {required bool Function() cancelled}) async {
    // Con tus gustos: los artistas que más escuchas guían la lista.
    var taste = '';
    try {
      final mine = (await ref.read(catalogRepositoryProvider).personalArtists()).take(8).toList();
      if (mine.isNotEmpty) {
        taste = ' Para guiarte, escucho mucho: ${mine.join(', ')}.';
      }
    } catch (e) {
      AppLog.w('library_vm', e);
    }
    try {
      final r = await ref.read(askAssistantProvider)('Arma una lista: $ask.$taste');
      if (cancelled()) return null;
      if (r.songs.isEmpty) {
        return 'No encontré canciones para eso. Prueba con otras palabras.';
      }
      final name = r.title.trim().isEmpty ? ask : r.title.trim();
      final p = await _pl.create(name);
      int n;
      try {
        n = await _pl.addMany(p.id, r.songs);
      } catch (_) {
        // No queda una lista vacía si algo falló al guardar.
        await _pl.delete(p.id);
        rethrow;
      }
      _bump();
      return r.source == 'Reglas simples'
          ? 'Lista «$name» con $n canciones (sin IA, con reglas simples).'
          : 'Lista «$name» con $n canciones.';
    } catch (e) {
      if (cancelled()) return null;
      AppLog.w('library_vm', e);
      return 'No pude armar la lista. Revisa tu conexión.';
    }
  }
}

final libraryViewModelProvider =
    NotifierProvider.autoDispose<LibraryViewModel, LibraryFilters>(
        LibraryViewModel.new);

// ------------------------------------------------------------------ Reglas

class LibraryLogic {
  LibraryLogic._();

  static const List<String> sortNames = ['Recientes', 'A–Z', 'Artista'];

  /// Fijadas arriba, en el orden en que se fijaron; el resto después.
  static List<Playlist> orderLists(List<Playlist> lists, List<String> pins) {
    final pinned = pins.toSet();
    return [
      for (final id in pins) ...lists.where((p) => p.id == id),
      ...lists.where((p) => !pinned.contains(p.id)),
    ];
  }

  static List<String> togglePin(List<String> pins, String id) =>
      pins.contains(id) ? (List.of(pins)..remove(id)) : [...pins, id];

  /// Aplica la búsqueda (título o artista) y el orden de la pestaña.
  static List<Song> apply(List<Song> songs, SongTabFilter f) {
    final q = f.query.trim().toLowerCase();
    var out = songs;
    if (q.isNotEmpty) {
      out = out
          .where((x) =>
              x.title.toLowerCase().contains(q) ||
              x.artist.toLowerCase().contains(q))
          .toList();
    }
    if (f.sort == 1) {
      out = List<Song>.of(out)
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (f.sort == 2) {
      out = List<Song>.of(out)
        ..sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
    }
    return out;
  }

  /// Nombre del otro modo, para los avisos.
  static String otherModeName(bool general) =>
      general ? 'Solo rock' : 'Todos los géneros';
}
