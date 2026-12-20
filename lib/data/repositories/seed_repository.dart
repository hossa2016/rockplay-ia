import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/mix_service.dart';
import '../../services/music_mode.dart';

/// Un grupo de artistas para elegir (por ejemplo «Rock en español»).
typedef SeedGroup = ({String title, List<String> artists});

/// «Elige tus bandas»: las bandas con que arranca Tu mix sin historial.
abstract interface class SeedRepository {
  /// Grupos del modo actual, con sus 8 artistas más conocidos.
  List<SeedGroup> groups();
  Future<List<String>> load();
  Future<void> save(List<String> names);

  /// Textos que cambian con el modo («Elige tus bandas» / «artistas»).
  String get title;
  String get otherLabel;
}

class AppSeedRepository implements SeedRepository {
  const AppSeedRepository();

  @override
  List<SeedGroup> groups() => [
        for (final g in MixService.genre)
          (title: g.title, artists: g.artists.take(8).toList()),
      ];

  @override
  Future<List<String>> load() => MixService.seedArtists();

  @override
  Future<void> save(List<String> names) => MixService.setSeedArtists(names);

  @override
  String get title => MusicModeService.profile.chooseArtists;

  @override
  String get otherLabel => MusicModeService.profile.otherArtist;
}

final seedRepositoryProvider =
    Provider<SeedRepository>((ref) => const AppSeedRepository());
