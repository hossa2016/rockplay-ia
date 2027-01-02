import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/concert_service.dart';
import '../../services/radar_service.dart';

export '../../services/concert_service.dart' show Concert, kMonthsShort;

/// Un vistazo rápido a los conciertos guardados, sin abrir la pantalla:
/// cuántas de tus bandas tienen fechas (acceso de Inicio) y los de una
/// banda que buscas (Buscar).
abstract interface class ConcertPeekRepository {
  /// Cuántas de tus bandas tienen conciertos próximos.
  Future<int> myBandsWithConcerts();

  /// Próximos conciertos de [band] (los ya guardados; hasta [max]).
  Future<List<Concert>> forBand(String band, {int max = 3});
}

class AppConcertPeekRepository implements ConcertPeekRepository {
  const AppConcertPeekRepository();

  @override
  Future<int> myBandsWithConcerts() async {
    await ConcertService.instance.ensureLoaded();
    final m = await RadarService.instance.matches();
    return {for (final x in m) x.$2.toLowerCase()}.length;
  }

  @override
  Future<List<Concert>> forBand(String band, {int max = 3}) async {
    final q = band.trim();
    if (q.length < 3) return const [];
    await ConcertService.instance.ensureLoaded();
    return upcomingFor(ConcertService.instance.state.value.items, q, DateTime.now())
        .take(max)
        .toList();
  }

  /// Aparte para probarlo: los de [band] desde hoy, por fecha (los sin
  /// fecha exacta al final).
  static List<Concert> upcomingFor(List<Concert> all, String band, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final out = [
      for (final c in all)
        if ((c.date == null || !c.date!.isBefore(today)) &&
            RadarService.matchBand(c, [band]) != null)
          c,
    ];
    out.sort((a, b) {
      final da = a.date, db = b.date;
      if (da == null) return db == null ? 0 : 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return out;
  }
}

final concertPeekRepositoryProvider =
    Provider<ConcertPeekRepository>((ref) => const AppConcertPeekRepository());
