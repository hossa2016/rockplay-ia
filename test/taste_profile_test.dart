import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/stats_service.dart';
import 'package:rockplay/services/taste_profile.dart';

void main() {
  test('lo reciente pesa más que lo viejo', () {
    final now = DateTime(2026, 12, 9);
    int ago(int d) => now.subtract(Duration(days: d)).millisecondsSinceEpoch ~/ 1000;
    final plays = [
      // Hace un año: 6 escuchas de Viejo.
      for (var i = 0; i < 6; i++) PlayEntry(ago(360), 'Banda Vieja', 't$i', '', ''),
      // Este mes: 3 escuchas de Nueva.
      for (var i = 0; i < 3; i++) PlayEntry(ago(10), 'Banda Nueva', 't$i', '', ''),
    ];
    expect(TasteProfile.rank(plays, now: now), ['Banda Nueva', 'Banda Vieja']);
  });
}
