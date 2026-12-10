import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/repositories/offline_repository.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/artist_info_service.dart';
import '../../services/block_service.dart';
import '../../services/deezer_service.dart';
import '../../services/mix_service.dart';
import '../../services/music_api_service.dart';
import '../../services/music_mode.dart';
import '../../services/prefs.dart';

// ------------------------------------------------------------ Dependencias
// Funciones pequeñas en vez de clases: en las pruebas se cambian por una
// respuesta fija con `overrideWithValue`.

/// Busca canciones en YouTube; emite la lista acumulada por páginas.
typedef SongSearch = Stream<List<Song>> Function(String query);

final songSearchProvider = Provider.autoDispose<SongSearch>((ref) {
  // Una instancia por pantalla: se cierra con ella.
  final api = MusicApiService();
  ref.onDispose(api.dispose);
  return (q) => api.searchStream(q, max: 300);
});

/// Sugerencias mientras se escribe (Deezer).
final suggestProvider = Provider<Future<List<String>> Function(String)>(
    (ref) => DeezerService().suggest);

/// Datos del artista que coincide con la búsqueda.
final artistLookupProvider = Provider<Future<ArtistInfo?> Function(String)>(
    (ref) => ArtistInfoService.instance.artist);

/// Búsquedas recientes, guardadas por modo.
class SearchHistoryStore {
  const SearchHistoryStore();

  String get _key => modeKey('search_hist_Buscar');

  Future<List<String>> load() async =>
      (await Prefs.get()).getStringList(_key) ?? const [];
  Future<void> save(List<String> l) async =>
      (await Prefs.get()).setStringList(_key, l);
}

final searchHistoryStoreProvider =
    Provider<SearchHistoryStore>((ref) => const SearchHistoryStore());

/// Tus MP3 y descargadas que coinciden con [query] (se recalcula al
/// guardar o borrar una canción).
final localHitsProvider =
    Provider.autoDispose.family<List<Song>, String>((ref, query) {
  final dl = ref.watch(offlineRepositoryProvider);
  watchListenable(ref, dl.revision);
  if (query.length < 2) return const [];
  return dl.search(SearchLogic.words(query));
});

// ------------------------------------------------------------------ Estado

class SearchState {
  /// Lo último buscado (no lo que se va escribiendo).
  final String query;
  final List<Song> results;

  /// Filtro de resultados: 0 todo, 1 canciones, 2 artistas.
  final int filter;
  final bool loading;
  final bool searched;
  final bool more;
  final String? error;

  /// Sube en cada búsqueda: descarta respuestas de búsquedas viejas.
  final int searchId;
  final ArtistInfo? artist;
  final bool artistLoading;
  final List<String> history;
  final List<String> suggestions;
  final bool showSuggestions;

  /// Filtro de la grilla de géneros (Pulso): Todos, Mis géneros, En español.
  final String genreFilter;

  /// «En tu teléfono»: ver todas o solo 5.
  final bool localAll;

  const SearchState({
    this.query = '',
    this.results = const [],
    this.filter = 0,
    this.loading = false,
    this.searched = false,
    this.more = false,
    this.error,
    this.searchId = 0,
    this.artist,
    this.artistLoading = false,
    this.history = const [],
    this.suggestions = const [],
    this.showSuggestions = false,
    this.genreFilter = 'Todos',
    this.localAll = false,
  });

  SearchState copyWith({
    String? query,
    List<Song>? results,
    int? filter,
    bool? loading,
    bool? searched,
    bool? more,
    String? Function()? error,
    int? searchId,
    ArtistInfo? Function()? artist,
    bool? artistLoading,
    List<String>? history,
    List<String>? suggestions,
    bool? showSuggestions,
    String? genreFilter,
    bool? localAll,
  }) =>
      SearchState(
        query: query ?? this.query,
        results: results ?? this.results,
        filter: filter ?? this.filter,
        loading: loading ?? this.loading,
        searched: searched ?? this.searched,
        more: more ?? this.more,
        error: error != null ? error() : this.error,
        searchId: searchId ?? this.searchId,
        artist: artist != null ? artist() : this.artist,
        artistLoading: artistLoading ?? this.artistLoading,
        history: history ?? this.history,
        suggestions: suggestions ?? this.suggestions,
        showSuggestions: showSuggestions ?? this.showSuggestions,
        genreFilter: genreFilter ?? this.genreFilter,
        localAll: localAll ?? this.localAll,
      );

  /// El artista solo se muestra cuando terminó de buscarse.
  ArtistInfo? get shownArtist => artistLoading ? null : artist;
}

// --------------------------------------------------------------- ViewModel

class SearchViewModel extends Notifier<SearchState> {
  Timer? _debounce;
  String _lastTyped = '';
  late SongSearch _searchSongs;

  @override
  SearchState build() {
    // Cada modo tiene sus búsquedas recientes: al cambiar, empieza de cero.
    ref.watch(musicModeProvider);
    // watch (no read): mantiene vivo el buscador mientras viva la pantalla.
    _searchSongs = ref.watch(songSearchProvider);
    _lastTyped = '';
    ref.onDispose(() => _debounce?.cancel());
    unawaited(_loadHistory());
    return const SearchState();
  }

  Future<void> _loadHistory() async {
    try {
      final l = await ref.read(searchHistoryStoreProvider).load();
      if (ref.mounted) state = state.copyWith(history: List.of(l));
    } catch (e) {
      AppLog.w('search_vm', e);
    }
  }

  Future<void> _saveHistory(List<String> l) async {
    try {
      await ref.read(searchHistoryStoreProvider).save(l);
    } catch (e) {
      AppLog.w('search_vm', e);
    }
  }

  /// Texto del buscador cambió: pide sugerencias tras 300 ms quieto.
  void onTyping(String text) {
    final q = text.trim();
    if (q == _lastTyped) return;
    _lastTyped = q;
    _debounce?.cancel();
    if (q.length < 2) {
      if (state.suggestions.isNotEmpty || state.showSuggestions) {
        state = state.copyWith(suggestions: const [], showSuggestions: false);
      }
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      List<String> r;
      try {
        r = await ref.read(suggestProvider)(q);
      } catch (e) {
        AppLog.w('search_vm', e);
        return;
      }
      if (!ref.mounted || _lastTyped != q) return;
      state = state.copyWith(suggestions: r, showSuggestions: r.isNotEmpty);
    });
  }

  Future<void> search(String text) async {
    final q = text.trim();
    if (q.isEmpty) return;
    _debounce?.cancel();
    _lastTyped = q;
    final hist = SearchLogic.pushHistory(state.history, q);
    unawaited(_saveHistory(hist));
    final id = state.searchId + 1;
    state = state.copyWith(
      query: q,
      history: hist,
      showSuggestions: false,
      loading: true,
      searched: true,
      error: () => null,
      localAll: false,
      searchId: id,
      results: const [],
      more: true,
      artist: () => null,
      artistLoading: true,
    );
    bool current() => ref.mounted && state.searchId == id;

    // ¿La búsqueda es un artista? Entonces se muestra su fila arriba.
    unawaited(ref.read(artistLookupProvider)(q).then((a) {
      if (!current()) return;
      final match = a != null && SearchLogic.sameName(a.name, q);
      state = state.copyWith(artist: () => match ? a : null, artistLoading: false);
    }).catchError((Object _) {
      if (current()) state = state.copyWith(artistLoading: false);
    }));

    try {
      await for (final r in _searchSongs(q)) {
        if (!current()) return;
        state = state.copyWith(results: r, loading: false);
      }
      if (!current()) return;
      state = state.copyWith(loading: false, more: false);
    } catch (e) {
      if (!current()) return;
      state = state.copyWith(
        loading: false,
        more: false,
        error: () => state.results.isEmpty
            ? 'No se pudo buscar. Revisa tu conexión e inténtalo de nuevo.'
            : null,
      );
    }
  }

  void setFilter(int f) => state = state.copyWith(filter: f);
  void setGenreFilter(String f) => state = state.copyWith(genreFilter: f);
  void toggleLocalAll() => state = state.copyWith(localAll: !state.localAll);

  /// Borra las recientes y devuelve las que había (para «Deshacer»).
  List<String> clearHistory() {
    final old = state.history;
    state = state.copyWith(history: const []);
    unawaited(_saveHistory(const []));
    return old;
  }

  void restoreHistory(List<String> old) {
    state = state.copyWith(history: old);
    unawaited(_saveHistory(old));
  }
}

final searchViewModelProvider =
    NotifierProvider.autoDispose<SearchViewModel, SearchState>(SearchViewModel.new);

// ------------------------------------------------------------------ Reglas

/// Reglas de la pantalla Buscar, sin estado.
class SearchLogic {
  SearchLogic._();

  /// La más nueva primero, sin repetir (sin importar mayúsculas), máximo 10.
  static List<String> pushHistory(List<String> history, String q) => [
        q,
        ...history.where((e) => e.toLowerCase() != q.toLowerCase()),
      ].take(10).toList();

  /// Mismo artista: sin «The», mayúsculas ni signos.
  static bool sameName(String a, String b) {
    String n(String x) => x
        .toLowerCase()
        .replaceAll(RegExp(r'^the\s+'), '')
        .replaceAll(RegExp(r'[^a-z0-9áéíóúñü]'), '');
    return n(a) == n(b);
  }

  /// Palabras normalizadas (sin tildes ni mayúsculas) para buscar en el
  /// teléfono: «cancion» encuentra «Canción».
  static List<String> words(String q) => [
        for (final w in q.split(RegExp(r'\s+')))
          if (BlockService.norm(w).isNotEmpty) BlockService.norm(w)
      ];

  /// Frase larga: quizá es un pedazo de la letra.
  static bool looksLikeLyric(String q) =>
      q.trim().split(RegExp(r'\s+')).length >= 4;

  static const List<String> rockGenres = [
    'Grunge',
    'Rock en español',
    'Heavy metal',
    'Rock clásico',
    'Hard rock',
    'Punk rock',
    'Rock alternativo',
    'Indie rock',
  ];
  static const List<String> generalGenres = [
    'Pop',
    'Salsa',
    'Reguetón',
    'Vallenato',
    'Rock',
    'Electrónica',
    'Jazz',
    'Clásica',
  ];
  static const List<String> spanishGenres = [
    'Pop latino',
    'Salsa',
    'Reguetón',
    'Vallenato',
    'Baladas',
    'Rock en español',
    'Merengue',
    'Bachata',
  ];
  static const List<String> genreFilters = ['Todos', 'Mis géneros', 'En español'];

  /// Géneros de la grilla según el modo y el filtro elegido.
  static List<String> genres(
      {required bool general,
      required String filter,
      required List<String> favGenres}) {
    if (!general) return rockGenres;
    if (filter == 'Mis géneros' && favGenres.isNotEmpty) return favGenres;
    if (filter == 'En español') return spanishGenres;
    return generalGenres;
  }

  /// Nombres de la cuadrícula que corresponden a un mix con otro título.
  static const Map<String, String> _genreAlias = {
    'grunge': 'Grunge y 90s',
    'rock alternativo': 'Alternativo 2000s',
    'indie rock': 'Indie y brit',
  };

  /// El mix de un género (por nombre exacto o por alias), si existe.
  static MixDef? mixFor(String name, [List<MixDef>? mixes]) {
    final want = (_genreAlias[name.toLowerCase()] ?? name).toLowerCase();
    for (final d in mixes ?? MixService.genre) {
      if (d.title.toLowerCase() == want) return d;
    }
    return null;
  }
}
