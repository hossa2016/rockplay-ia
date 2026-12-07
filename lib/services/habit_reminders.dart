import 'alarm_service.dart';
import 'concert_night.dart';
import 'flyer_inbox.dart';
import 'radar_service.dart';

/// Avisos que crean hábito alrededor de los conciertos de tus bandas:
/// - la víspera a las 6 p. m.: «Mañana toca X: repasa la previa»;
/// - el día después a la 1 p. m., si hiciste quiniela: «¿Ya salió el
///   setlist? Mira tus puntos».
/// Se reprograman al abrir la app y al guardar una quiniela (mismo id por
/// concierto, así no se duplican).
class HabitReminders {
  HabitReminders._();

  static int _id(String band, DateTime d, int kind) =>
      800000 + ('${band.toLowerCase()}|${ConcertNight.day(d)}|$kind'.hashCode & 0x1FFFF);

  static Future<void> schedule() async {
    try {
      final now = DateTime.now();
      for (final m in (await RadarService.instance.matches()).take(10)) {
        final c = m.$1;
        final d = c.date;
        if (d == null) continue;
        final day = DateTime(d.year, d.month, d.day);
        if (day.isBefore(DateTime(now.year, now.month, now.day))) continue;
        await AlarmService.instance.notifyAt(
            _id(c.band, d, 1),
            'Mañana toca ${c.band}',
            'Repasa la previa y haz tu quiniela del setlist.',
            day.subtract(const Duration(hours: 6))); // víspera, 6 p. m.
        if (await ConcertNight.bet(c.band, d) != null) {
          await AlarmService.instance.notifyAt(
              _id(c.band, d, 2),
              '¿Ya salió el setlist de ${c.band}?',
              'Abre Prepárate y mira cuántos puntos sacaste.',
              day.add(const Duration(days: 1, hours: 13)));
        }
      }
      // Flyers guardados desde «Compartir».
      for (final f in await FlyerInbox.upcoming()) {
        final d = f.date;
        if (d == null) continue;
        final day = DateTime(d.year, d.month, d.day);
        await AlarmService.instance.notifyAt(
            _id(f.band, d, 3),
            'Mañana: ${f.band}',
            f.venue.isEmpty ? 'Lo guardaste en tu buzón de flyers.' : 'En ${f.venue}. Lo guardaste en tu buzón de flyers.',
            day.subtract(const Duration(hours: 6)));
      }
    } catch (_) {}
  }
}
