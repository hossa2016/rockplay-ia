import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/artist_info_service.dart';
import '../../services/deezer_service.dart';
import '../../services/download_service.dart';
import '../../services/lyrics_service.dart';
import '../../services/mix_service.dart';
import '../../services/music_api_service.dart';
import '../../services/music_mode.dart';
import '../../services/prefs.dart';

export '../../services/artist_info_service.dart' show ArtistInfo;

// Lo que Buscar pide afuera (YouTube, Deezer y tus búsquedas recientes).
// Antes vivía en search_viewmodel.dart, que importaba los servicios.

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

/// Canciones guardadas en el teléfono (para oírlas sin internet).
final downloadedSongsProvider =
    Provider<List<Song> Function()>((ref) => () => DownloadService.instance.songs);

/// Sugerencias mientras se escribe (Deezer).
/// Mix de un género o ánimo (70 canciones, 4 por artista, en orden).
final genreMixProvider = Provider<Stream<List<Song>> Function(MixDef)>((ref) =>
    (d) => MixService.buildMix(MixService.pool(d), pick: 70, perArtist: 4, keepOrder: true));

/// Buscar por letra: (artista, título, fragmento) de cada coincidencia.
final byLyricProvider = Provider<Future<List<(String, String, String)>> Function(String)>(
    (ref) => LyricsService.instance.byLyric);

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

