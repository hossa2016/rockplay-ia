import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/mode_catalog.dart';
import 'package:rockplay/services/rock_catalog.dart';

void main() {
  test('Solo rock: el catálogo sale de RockCatalog', () {
    // Sin cargar preferencias el modo es Solo rock.
    expect(ModeCatalog.genre.map((m) => m.title), contains('Rock clásico'));
    expect(ModeCatalog.seeds, RockCatalog.seeds);
    expect(ModeCatalog.neighbors['Tranquilo'], isNotEmpty);
    expect(ModeCatalog.fallback, isNotEmpty);
  });

  test('los vecinos de cada mix existen en el catálogo', () {
    final titles = {
      for (final m in [...RockCatalog.genre, ...RockCatalog.mood]) m.title
    };
    for (final e in RockCatalog.neighbors.entries) {
      expect(titles, contains(e.key));
      for (final n in e.value) {
        expect(titles, contains(n), reason: '${e.key} → $n');
      }
    }
  });
}
