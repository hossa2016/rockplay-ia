import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/download_service.dart';

/// Canciones que suenan sin internet: tus MP3 y las descargadas.
abstract interface class OfflineRepository {
  /// Sube cada vez que se guarda o se borra una canción.
  ValueListenable<int> get revision;

  /// Las que tienen todas las [words] en el título o el artista.
  List<Song> search(List<String> words);
}

class DeviceOfflineRepository implements OfflineRepository {
  const DeviceOfflineRepository(this._d);
  final DownloadService _d;

  @override
  ValueListenable<int> get revision => _d.revision;
  @override
  List<Song> search(List<String> words) => _d.search(words);
}

final offlineRepositoryProvider = Provider<OfflineRepository>(
    (ref) => DeviceOfflineRepository(DownloadService.instance));
