import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/download_service.dart';
import '../../services/music_mode.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';
import '../../services/prefs.dart';

export '../../services/download_service.dart' show OfflineEntry;

/// Todo lo que «Descargadas» y «Mis MP3» necesitan de fuera: los archivos
/// guardados, cargar MP3, borrar, pasarlos a una lista y el orden elegido.
abstract class DownloadsRepository {
  /// Cambia cada vez que se agrega o borra algo.
  ValueListenable<int> get revision;

  /// Descargas en curso (id → avance de 0 a 1).
  ValueListenable<Map<String, double>> get progress;

  Future<void> load();
  List<OfflineEntry> itemsOf({required bool mp3});
  int totalBytesOf({required bool mp3});

  /// Guardadas antes de separar por modo (se ven en los dos).
  int sharedCount({required bool mp3});
  Future<void> claimShared({required bool mp3});

  /// Copia un archivo del teléfono a «Mis MP3».
  Future<Song> importFile(String path, String name);

  /// Agrega canciones a una lista; devuelve cuántas eran nuevas.
  Future<int> addToList(String listId, List<Song> songs);

  Future<void> remove(Song s);
  Future<void> clear({required bool mp3});

  /// Orden guardado (0 recientes, 1 A-Z, 2 artista, 3 álbum).
  Future<int> sortOf({required bool mp3});
  Future<void> setSort({required bool mp3, required int sort});

  bool get generalMode;
}

class AppDownloadsRepository implements DownloadsRepository {
  DownloadService get _dl => DownloadService.instance;

  @override
  ValueListenable<int> get revision => _dl.revision;
  @override
  ValueListenable<Map<String, double>> get progress => _dl.progress;
  @override
  Future<void> load() => _dl.load();
  @override
  List<OfflineEntry> itemsOf({required bool mp3}) => _dl.itemsOf(mp3: mp3);
  @override
  int totalBytesOf({required bool mp3}) => _dl.totalBytesOf(mp3: mp3);
  @override
  int sharedCount({required bool mp3}) => _dl.sharedCount(mp3: mp3);
  @override
  Future<void> claimShared({required bool mp3}) => _dl.claimShared(mp3: mp3);
  @override
  Future<Song> importFile(String path, String name) =>
      _dl.importFile(path, name);

  @override
  Future<int> addToList(String listId, List<Song> songs) async {
    final n = await PlaylistService.instance.addMany(listId, songs);
    PlaybackUi.instance.bumpLibrary();
    return n;
  }

  @override
  Future<void> remove(Song s) => _dl.remove(s);
  @override
  Future<void> clear({required bool mp3}) => _dl.clear(mp3: mp3);

  static String _sortKey(bool mp3) => 'offline_sort_${mp3 ? 'mp3' : 'web'}';

  @override
  Future<int> sortOf({required bool mp3}) async =>
      (await Prefs.get()).getInt(_sortKey(mp3)) ?? 0;

  @override
  Future<void> setSort({required bool mp3, required int sort}) async =>
      (await Prefs.get()).setInt(_sortKey(mp3), sort);

  @override
  bool get generalMode => MusicModeService.general;
}

final downloadsRepositoryProvider =
    Provider<DownloadsRepository>((ref) => AppDownloadsRepository());
