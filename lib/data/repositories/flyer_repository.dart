import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/flyer_inbox.dart';
import '../../services/habit_reminders.dart';

export '../../services/flyer_inbox.dart' show Flyer;

/// Buzón de flyers: conciertos compartidos desde otras apps, con aviso la
/// víspera.
abstract interface class FlyerRepository {
  /// Lee banda, lugar, ciudad, hora y fecha del texto del flyer.
  Future<Flyer> parse(String text);
  Future<List<Flyer>> upcoming();

  /// Guarda (o borra) y vuelve a programar los avisos.
  Future<void> add(Flyer f);
  Future<void> remove(Flyer f);
  DateTime now();
}

class AppFlyerRepository implements FlyerRepository {
  const AppFlyerRepository();

  @override
  Future<Flyer> parse(String text) => FlyerInbox.parse(text);

  @override
  Future<List<Flyer>> upcoming() => FlyerInbox.upcoming();

  @override
  Future<void> add(Flyer f) async {
    await FlyerInbox.add(f);
    await HabitReminders.schedule();
  }

  @override
  Future<void> remove(Flyer f) async {
    await FlyerInbox.remove(f);
    await HabitReminders.schedule(); // quita su aviso
  }

  @override
  DateTime now() => DateTime.now();
}

final flyerRepositoryProvider =
    Provider<FlyerRepository>((ref) => const AppFlyerRepository());
