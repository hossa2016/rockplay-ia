import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/eq_service.dart';

/// El sonido de lo que suena: el preajuste del ecualizador elegido para la
/// canción actual (lo usa el reproductor para su aspecto).
abstract interface class SoundRepository {
  /// Avisa cuando cambia la sugerencia (nueva canción o nuevo ajuste).
  Listenable get changes;

  /// Preajuste sugerido para la canción actual (o el elegido a mano).
  String get preset;
}

class AppSoundRepository implements SoundRepository {
  const AppSoundRepository();

  @override
  Listenable get changes => EqService.instance;

  @override
  String get preset =>
      EqService.instance.suggestion?.preset ?? EqService.instance.preset;
}

final soundRepositoryProvider =
    Provider<SoundRepository>((ref) => const AppSoundRepository());
