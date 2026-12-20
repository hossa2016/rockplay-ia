import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/help_settings.dart';
import '../../services/music_mode.dart';

/// Guía de bienvenida: el nombre de la app según el modo y marcarla vista.
abstract interface class OnboardingRepository {
  String get appName;

  /// Modo general (Pulso) o rock.
  bool get general;
  Future<void> markSeen();
}

class AppOnboardingRepository implements OnboardingRepository {
  const AppOnboardingRepository();

  @override
  String get appName => MusicModeService.appName;

  @override
  bool get general => MusicModeService.general;

  @override
  Future<void> markSeen() => HelpSettings.markOnboarding(true);
}

final onboardingRepositoryProvider =
    Provider<OnboardingRepository>((ref) => const AppOnboardingRepository());
