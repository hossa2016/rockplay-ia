import 'package:flutter/foundation.dart';

import 'alarm_service.dart';
import 'concert_night.dart';
import 'concert_service.dart';
import 'flyer_inbox.dart';
import 'prefs.dart';
import 'radar_service.dart';
import 'app_log.dart';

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

  /// Se pueden apagar en Ajustes.
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);

  static Future<bool> enabled() async =>
      on.value = (await Prefs.get()).getBool('habit_on') ?? true;

  static Future<void> setEnabled(bool v) async {
    on.value = v;
    await (await Prefs.get()).setBool('habit_on', v);
    if (v) {
      await schedule();
    } else {
      await cancelAll();
    }
  }

  static const String _idsKey = 'habit_ids';

  /// Cancela todos los avisos programados (al apagar o antes de reprogramar,
  /// así no queda el de un flyer borrado).
  static Future<void> cancelAll() async {
    final sp = await Prefs.get();
    for (final s in sp.getStringList(_idsKey) ?? const <String>[]) {
      final id = int.tryParse(s);
      if (id != null) await AlarmService.instance.cancel(id);
    }
    await sp.setStringList(_idsKey, const []);
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<void> schedule() async {
    try {
      // Sin la lista de conciertos cargada no se reprograma (si no, se
      // borrarían los avisos ya puestos). Se intenta cargar primero.
      if (ConcertService.instance.state.value.items.isEmpty) {
        try {
          await ConcertService.instance.loadCache().timeout(const Duration(seconds: 20));
        } catch (e) { AppLog.w('habit_reminders', e); }
        if (ConcertService.instance.state.value.items.isEmpty &&
            (await FlyerInbox.upcoming()).isEmpty) {
          return;
        }
      }
      await cancelAll();
      // Avisos de la versión anterior (ids sin registrar): se limpian una vez.
      final sp0 = await Prefs.get();
      if (!(sp0.getBool('habit_legacy_clean') ?? false)) {
        for (final m in await RadarService.instance.matches()) {
          final d = m.$1.date;
          if (d == null) continue;
          for (var k = 1; k <= 3; k++) {
            await AlarmService.instance.cancel(_id(m.$1.band, d, k));
          }
        }
        await sp0.setBool('habit_legacy_clean', true);
      }
      if (!await enabled()) return;
      final ids = <String>[];
      Future<void> at(int id, String t, String b, DateTime w, String route) async {
        if (w.isBefore(DateTime.now())) return;
        ids.add('$id');
        await AlarmService.instance.notifyAt(id, t, b, w, route: route);
      }
      final now = DateTime.now();
      for (final m in (await RadarService.instance.matches()).take(10)) {
        final c = m.$1;
        final d = c.date;
        if (d == null) continue;
        final day = DateTime(d.year, d.month, d.day);
        if (day.isBefore(DateTime(now.year, now.month, now.day))) continue;
        final route = 'go:prep:${c.band}|${_day(d)}';
        await at(
            _id(c.band, d, 1),
            'Mañana toca ${c.band}',
            'Repasa la previa, haz tu quiniela y deja el teléfono cargando esta noche.',
            day.subtract(const Duration(hours: 6)), route); // víspera, 6 p. m.
        if (await ConcertNight.bet(c.band, d) != null) {
          await at(
              _id(c.band, d, 2),
              '¿Ya salió el setlist de ${c.band}?',
              'Abre Prepárate y mira cuántos puntos sacaste.',
              day.add(const Duration(days: 1, hours: 13)), route);
        }
      }
      // Flyers guardados desde «Compartir».
      for (final f in await FlyerInbox.upcoming()) {
        final d = f.date;
        if (d == null) continue;
        final day = DateTime(d.year, d.month, d.day);
        await at(
            _id(f.band, d, 3),
            'Mañana: ${f.band}',
            f.venue.isEmpty ? 'Lo guardaste en tu buzón de flyers.' : 'En ${f.venue}. Lo guardaste en tu buzón de flyers.',
            day.subtract(const Duration(hours: 6)), 'go:flyers');
      }
      await (await Prefs.get()).setStringList(_idsKey, ids);
    } catch (e) { AppLog.w('habit_reminders', e); }
  }

  /// «Modo noche de concierto»: hoy hay un concierto tuyo (con quiniela,
  /// en el buzón de flyers o de tus bandas). Devuelve la banda o null.
  static Future<String?> concertToday({DateTime? now}) async {
    final n = now ?? DateTime.now();
    bool same(DateTime d) => d.year == n.year && d.month == n.month && d.day == n.day;
    try {
      for (final f in await FlyerInbox.upcoming()) {
        if (f.date != null && same(f.date!)) return f.band;
      }
      // Solo si vas: hiciste la quiniela de ese concierto.
      for (final m in await RadarService.instance.matches()) {
        final d = m.$1.date;
        if (d != null && same(d) && await ConcertNight.bet(m.$1.band, d) != null) {
          return m.$1.band;
        }
      }
    } catch (e) { AppLog.w('habit_reminders', e); }
    return null;
  }
}
