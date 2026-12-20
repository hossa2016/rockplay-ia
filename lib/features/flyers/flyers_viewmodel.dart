import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/flyer_repository.dart';

export '../../data/repositories/flyer_repository.dart'
    show FlyerRepository, Flyer, flyerRepositoryProvider;

class FlyerLogic {
  FlyerLogic._();

  static const _m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  static String date(DateTime? d) =>
      d == null ? 'Sin fecha' : '${d.day} ${_m[d.month - 1]} ${d.year}';

  /// Fecha, hora, lugar y ciudad (lo que haya).
  static String subtitle(Flyer f) => [
        date(f.date),
        if (f.time.isNotEmpty) f.time,
        if (f.venue.isNotEmpty) f.venue,
        if (f.city.isNotEmpty) f.city,
      ].join(' · ');

  /// Flyer listo para guardar; null si falta la banda.
  static Flyer? build(
      {required String band,
      String venue = '',
      String city = '',
      String time = '',
      DateTime? date,
      String raw = ''}) {
    final b = band.trim();
    if (b.isEmpty) return null;
    return Flyer(
        band: b, venue: venue.trim(), city: city.trim(), time: time.trim(), date: date, raw: raw);
  }
}

/// Flyers que todavía no pasaron.
final flyersProvider = FutureProvider.autoDispose<List<Flyer>>(
    (ref) => ref.watch(flyerRepositoryProvider).upcoming());

