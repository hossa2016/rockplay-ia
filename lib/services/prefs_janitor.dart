import 'dart:convert';

import 'prefs.dart';
import 'app_log.dart';

/// Limpia preferencias viejas que se acumulan (cachés de ensayo y del árbol
/// del riff vencidas, quinielas de conciertos de hace más de un año). Corre
/// una vez por semana, unos segundos después de abrir.
class PrefsJanitor {
  PrefsJanitor._();

  static const _lastKey = 'janitor_last';

  static Future<int> run({DateTime? now}) async {
    final n = now ?? DateTime.now();
    final sp = await Prefs.get();
    final last = sp.getInt(_lastKey) ?? 0;
    if (n.millisecondsSinceEpoch - last < const Duration(days: 7).inMilliseconds) {
      return 0;
    }
    var removed = 0;
    for (final k in sp.getKeys().toList()) {
      if (shouldRemove(k, sp.get(k), n)) {
        await sp.remove(k);
        removed++;
      }
    }
    await sp.setInt(_lastKey, n.millisecondsSinceEpoch);
    return removed;
  }

  static final RegExp _date = RegExp(r'_(\d{4})-(\d{2})-(\d{2})$');

  /// Público para las pruebas.
  static bool shouldRemove(String key, Object? value, DateTime now) {
    // Cachés con fecha de creación («at»): vencen a los 30 días.
    if (value is String &&
        (key.contains('rehearsal_') ||
            key.contains('riff_') ||
            key.contains('lesson_') ||
            // Setlists y canciones de discos: se volvían a guardar sin fin.
            key.startsWith('setlist_') ||
            key.contains('rl_tracks_')) &&
        value.startsWith('{')) {
      try {
        final at = (jsonDecode(value) as Map)['at'];
        if (at is num &&
            now.millisecondsSinceEpoch - at > const Duration(days: 31).inMilliseconds) {
          return true;
        }
      } catch (e) { AppLog.w('prefs_janitor', e); }
      return false;
    }
    // Quinielas y retos de amigos de conciertos de hace más de 400 días.
    if (key.startsWith('cn_bet_') || key.startsWith('cn_friends_')) {
      final m = _date.firstMatch(key);
      if (m == null) return false;
      final d = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
      return now.difference(d).inDays > 400;
    }
    return false;
  }
}
