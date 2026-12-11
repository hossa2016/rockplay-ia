import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/lru_map.dart';

void main() {
  test('borra la que lleva más tiempo sin usarse', () {
    final m = LruMap<String, int>(2);
    m['a'] = 1;
    m['b'] = 2;
    expect(m['a'], 1); // «a» se usó: ahora la más vieja es «b»
    m['c'] = 3;
    expect(m.containsKey('b'), isFalse);
    expect(m.keys, ['a', 'c']);
    expect(m.length, 2);
  });

  test('guarda null como valor (caché de «no encontrado»)', () {
    final m = LruMap<String, int?>(3);
    m['x'] = null;
    expect(m.containsKey('x'), isTrue);
    expect(m['x'], isNull);
  });
}
