import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/concert_peek_repository.dart';

void main() {
  test('conciertos de la banda buscada: desde hoy y por fecha', () {
    final now = DateTime(2027, 1, 10);
    Concert c(String band, DateTime? d) =>
        Concert(band: band, city: 'Bogotá', venue: 'Movistar Arena', date: d);
    final all = [
      c('Aterciopelados', DateTime(2027, 4, 2)),
      c('Aterciopelados', DateTime(2027, 1, 5)), // ya pasó
      c('Metallica', DateTime(2027, 2, 1)),
      c('Aterciopelados', null), // por confirmar
      c('Aterciopelados', DateTime(2027, 3, 14)),
    ];
    final l = AppConcertPeekRepository.upcomingFor(all, 'aterciopelados', now);
    expect(l.map((x) => x.date), [DateTime(2027, 3, 14), DateTime(2027, 4, 2), null]);
  });
}
