import 'dart:collection';

/// Mapa con tope: al pasar de [capacity] entradas se borra la que lleva más
/// tiempo sin usarse. Para las cachés en memoria (búsquedas, letras, info
/// de artistas), que antes crecían sin límite mientras la app seguía
/// abierta.
class LruMap<K, V> extends MapBase<K, V> {
  LruMap(this.capacity) : assert(capacity > 0);

  final int capacity;
  final LinkedHashMap<K, V> _m = LinkedHashMap<K, V>();

  @override
  V? operator [](Object? key) {
    if (!_m.containsKey(key)) return null;
    // Leer cuenta como uso: pasa al final (la más reciente).
    final k = key as K;
    final v = _m.remove(k) as V;
    _m[k] = v;
    return v;
  }

  @override
  void operator []=(K key, V value) {
    _m.remove(key);
    _m[key] = value;
    while (_m.length > capacity) {
      _m.remove(_m.keys.first);
    }
  }

  @override
  bool containsKey(Object? key) => _m.containsKey(key);

  @override
  void clear() => _m.clear();

  @override
  Iterable<K> get keys => _m.keys;

  @override
  int get length => _m.length;

  @override
  V? remove(Object? key) => _m.remove(key);
}
