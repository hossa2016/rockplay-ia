import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/concert_service.dart';

void main() {
  final soon = DateTime.now().add(const Duration(days: 10));
  final d = DateTime(soon.year, soon.month, soon.day);
  final later = d.add(const Duration(days: 7));

  Concert c(String band, DateTime? date, {String venue = 'Teatro Royal'}) =>
      Concert(band: band, city: 'Bogotá', venue: venue, date: date);

  test('lo que falta en dos búsquedas seguidas se descarta', () {
    final inventado = c('Banda Fantasma', d);
    var list = ConcertService.mergeResults([c('Otra', d, venue: 'Bar X')], [inventado]);
    expect(list.any((x) => x.band == 'Banda Fantasma'), isTrue);
    list = ConcertService.mergeResults([c('Otra', d, venue: 'Bar X')], list);
    expect(list.any((x) => x.band == 'Banda Fantasma'), isFalse);
  });

  test('si reaparece, vuelve a empezar la cuenta', () {
    var list = ConcertService.mergeResults([c('Otra', d, venue: 'Bar X')], [c('Real', d)]);
    list = ConcertService.mergeResults([c('Real', d)], list);
    list = ConcertService.mergeResults([c('Otra', d, venue: 'Bar X')], list);
    expect(list.any((x) => x.band == 'Real'), isTrue);
  });

  test('cambio de fecha en el mismo lugar: no sale dos veces', () {
    final list = ConcertService.mergeResults([c('Real', later)], [c('Real', d)]);
    expect(list.where((x) => x.band == 'Real').length, 1);
    expect(list.firstWhere((x) => x.band == 'Real').date, later);
  });

  test('misma banda en dos ciudades: se quedan las dos', () {
    final list = ConcertService.mergeResults(
        [c('Real', later, venue: 'Movistar Arena')],
        [c('Real', d, venue: 'Teatro Metropolitano')]);
    expect(list.where((x) => x.band == 'Real').length, 2);
  });
}
