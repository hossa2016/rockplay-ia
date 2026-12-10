import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/catalog_repository.dart';
import 'package:rockplay/data/repositories/concert_repository.dart';
import 'package:rockplay/data/repositories/library_repository.dart';
import 'package:rockplay/data/repositories/offline_repository.dart';

void main() {
  test('por defecto, cada repositorio usa los datos reales de la app', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(libraryRepositoryProvider), isA<LocalLibraryRepository>());
    expect(c.read(playlistRepositoryProvider), isA<LocalPlaylistRepository>());
    expect(c.read(concertRepositoryProvider), isA<LiveConcertRepository>());
    expect(c.read(catalogRepositoryProvider), isA<OnlineCatalogRepository>());
    expect(c.read(offlineRepositoryProvider), isA<DeviceOfflineRepository>());
  });
}
