import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/shell_repository.dart';

Concert _c(String b, DateTime? d) => Concert(band: b, city: 'Bogotá', venue: 'X', date: d);

void main() {
  test('el aviso abre la previa del concierto de esa banda (y esa fecha)', () {
    final l = [
      _c('Caifanes', DateTime(2027, 1, 10)),
      _c('caifanes', DateTime(2027, 3, 5)),
      _c('Sin fecha', null),
    ];
    expect(ShellLogic.concertFor(l, 'CAIFANES')!.date, DateTime(2027, 1, 10));
    expect(ShellLogic.concertFor(l, 'Caifanes', '2027-03')!.date, DateTime(2027, 3, 5));
    expect(ShellLogic.concertFor(l, 'Sin fecha'), isNull);
    expect(ShellLogic.concertFor(l, 'Zoé'), isNull);
  });
}
