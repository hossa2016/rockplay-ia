import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/import_service.dart';
import '../../services/list_share.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';

/// Lo compartido con RockPlay desde otra app: listas «rpl1.…», listas de
/// YouTube o un video suelto, y guardarlas en Mi música.
abstract interface class SharedImportRepository {
  /// El código de lista «rpl1.…» dentro del texto, si hay.
  String? listCode(String text);

  /// Nombre y canciones del código; null si llegó cortado.
  (String, List<Song>)? unpack(String code);
  bool isYoutubeList(String text);
  Future<(String, List<Song>)> readYoutubeList(String text);
  String? videoId(String text);

  /// Crea la lista y devuelve cuántas canciones se guardaron.
  Future<int> save(String title, List<Song> songs);
}

class AppSharedImportRepository implements SharedImportRepository {
  const AppSharedImportRepository();

  @override
  String? listCode(String text) => ListShare.find(text);

  @override
  (String, List<Song>)? unpack(String code) => ListShare.unpack(code);

  @override
  bool isYoutubeList(String text) =>
      ImportService.isYoutube(text) || ImportService.isSpotify(text);

  @override
  Future<(String, List<Song>)> readYoutubeList(String text) => ImportService.parse(text);

  @override
  String? videoId(String text) => ListShare.videoIdOf(text);

  @override
  Future<int> save(String title, List<Song> songs) async {
    final p = await PlaylistService.instance.create(title);
    final n = await PlaylistService.instance.addMany(p.id, songs);
    PlaybackUi.instance.bumpLibrary();
    return n;
  }
}

final sharedImportRepositoryProvider =
    Provider<SharedImportRepository>((ref) => const AppSharedImportRepository());
