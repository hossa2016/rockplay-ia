import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/phone_guide.dart';

/// Atajos a los ajustes del teléfono que evitan que el sistema cierre la
/// app (sobre todo en Xiaomi).
abstract interface class PhoneRepository {
  Future<void> openAutostart();
  Future<void> openBattery();
}

class AppPhoneRepository implements PhoneRepository {
  const AppPhoneRepository();

  @override
  Future<void> openAutostart() => PhoneGuide.openAutostart();

  @override
  Future<void> openBattery() => PhoneGuide.openBattery();
}

final phoneRepositoryProvider =
    Provider<PhoneRepository>((ref) => const AppPhoneRepository());
