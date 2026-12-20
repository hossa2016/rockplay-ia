import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/amp_tuner.dart';
import '../../services/mix_service.dart';

export '../../services/amp_tuner.dart' show AmpTuner;

/// «Afinador de distorsión»: las cuatro perillas que mueven Tu mix.
abstract interface class AmpRepository {
  Future<AmpTuner> load();
  Future<void> save(AmpTuner t);

  /// Los géneros a los que más se parece la posición de las perillas.
  List<String> nearest(AmpTuner t);
}

class AppAmpRepository implements AmpRepository {
  const AppAmpRepository();

  @override
  Future<AmpTuner> load() => AmpTuner.load();

  @override
  Future<void> save(AmpTuner t) => t.save();

  @override
  List<String> nearest(AmpTuner t) =>
      [for (final g in t.nearestGenres(MixService.genre)) g.title];
}

final ampRepositoryProvider =
    Provider<AmpRepository>((ref) => const AppAmpRepository());
