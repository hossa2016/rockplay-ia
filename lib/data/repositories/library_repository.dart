import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/library_service.dart';
import '../../services/playlist_service.dart';

export '../../services/playlist_service.dart' show Playlist;

/// Favoritas e historial del modo activo.
///
/// Los ViewModels hablan con esta interfaz, no con [LibraryService]: en las
/// pruebas se cambia por una en memoria sin tocar el disco.
abstract interface class LibraryRepository {
  Future<List<Song>> favorites();
  Future<List<Song>> history();

  /// Favoritas guardadas en el otro modo.
  Future<int> otherModeFavoritesCount();

  /// true si quedó como favorita.
  Future<bool> toggleFavorite(Song song);
  Future<void> clearHistory();
}

/// La biblioteca guardada en el teléfono.
class LocalLibraryRepository implements LibraryRepository {
  const LocalLibraryRepository(this._s);
  final LibraryService _s;

  @override
  Future<List<Song>> favorites() => _s.favorites();
  @override
  Future<List<Song>> history() => _s.history();
  @override
  Future<int> otherModeFavoritesCount() => _s.otherModeFavoritesCount();
  @override
  Future<bool> toggleFavorite(Song song) => _s.toggleFavorite(song);
  @override
  Future<void> clearHistory() => _s.clearHistory();
}

final libraryRepositoryProvider = Provider<LibraryRepository>(
    (ref) => LocalLibraryRepository(LibraryService.instance));

/// Listas propias (y las del otro modo, que se pueden traer).
abstract interface class PlaylistRepository {
  Future<List<Playlist>> all();
  Future<List<Playlist>> others();
  Future<Playlist> create(String name);
  Future<void> rename(String id, String name);

  /// Visible en los dos modos o solo en el suyo.
  Future<void> setBoth(String id, bool both);

  /// Borra; devuelve la lista y su lugar para «Deshacer».
  Future<(Playlist, int)?> delete(String id);
  Future<void> restore(Playlist p, int index);
  Future<void> setOrder(String id, List<Song> songs);

  /// Cuántas canciones nuevas se agregaron.
  Future<int> addMany(String id, List<Song> songs);
  Future<void> removeSong(String id, Song song);
}

/// Las listas guardadas en el teléfono.
class LocalPlaylistRepository implements PlaylistRepository {
  const LocalPlaylistRepository(this._s);
  final PlaylistService _s;

  @override
  Future<List<Playlist>> all() => _s.all();
  @override
  Future<List<Playlist>> others() => _s.others();
  @override
  Future<Playlist> create(String name) => _s.create(name);
  @override
  Future<void> rename(String id, String name) => _s.rename(id, name);
  @override
  Future<void> setBoth(String id, bool both) => _s.setBoth(id, both);
  @override
  Future<(Playlist, int)?> delete(String id) => _s.delete(id);
  @override
  Future<void> restore(Playlist p, int index) => _s.restore(p, index);
  @override
  Future<void> setOrder(String id, List<Song> songs) => _s.setOrder(id, songs);
  @override
  Future<int> addMany(String id, List<Song> songs) => _s.addMany(id, songs);
  @override
  Future<void> removeSong(String id, Song song) => _s.removeSong(id, song);
}

final playlistRepositoryProvider = Provider<PlaylistRepository>(
    (ref) => LocalPlaylistRepository(PlaylistService.instance));
