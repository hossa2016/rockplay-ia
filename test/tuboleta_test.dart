import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/concert_service.dart';

void main() {
  final html = File('test/fixtures/tuboleta_conciertos.html').readAsStringSync();
  final today = DateTime(2026, 12, 10);
  final list = TuBoleta.parse(html, today: today);

  test('lee artista, lugar, ciudad, fecha y enlace', () {
    final m = list.firstWhere((c) => c.band == 'Melendi');
    expect(m.venue, 'DAVIarena');
    expect(m.city, 'Medellín');
    // Febrero ya pasó este año: es el próximo.
    expect(m.date, DateTime(2027, 2, 12));
    expect(m.tickets, 'https://www.tuboleta.com/es/eventos/melendi-pop-rock-tour-medellin');
    expect(m.kind, 'escenario');
  });

  test('dos fechas = dos conciertos; diciembre sigue siendo este año', () {
    final s = list.where((c) => c.band == 'Soda Stereo').toList();
    expect(s.map((c) => c.date), [DateTime(2026, 12, 10), DateTime(2026, 12, 11)]);
  });

  test('quita la ciudad repetida al final del nombre', () {
    expect(list.any((c) => c.band == 'Niche Sinfónico Tour 2027'), isTrue);
  });

  test('sin fecha queda «Por confirmar»; nombres normales no se tocan', () {
    final b = list.firstWhere((c) => c.band == 'Grupo Bahía');
    expect(b.date, isNull);
    expect(b.when, 'Por confirmar');
  });

  test('respeta siglas y entidades', () {
    expect(list.any((c) => c.band == 'OFB & AC/DC Tributo'), isTrue);
  });

  test('página sin tarjetas: lista vacía', () {
    expect(TuBoleta.parse('<html></html>', today: today), isEmpty);
  });
}
