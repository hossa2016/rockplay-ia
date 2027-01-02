import 'dart:convert';

import '../models/song.dart';
import 'app_log.dart';
import 'prefs.dart';

/// Canciones que saltaste en los primeros 30 s (las últimas 60). El
/// asistente las evita en las listas siguientes: así aprende de lo que no
/// te gustó, solo con «Aprender de lo que escucho».
class SkipMemory {
  SkipMemory._();
  static final SkipMemory instance = SkipMemory._();

  static const _key = 'skip_memory_v1';
  static const max = 60;
  final List<String> _items = []; // «artista - título», la más nueva primero
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await Prefs.get();
      final j = jsonDecode(sp.getString(_key) ?? '[]');
      if (j is List) _items.addAll(j.whereType<String>());
    } catch (e) {
      AppLog.w('skip_memory', e);
    }
  }

  static String label(Song s) => '${s.artist} - ${s.title}';

  /// Anota un salto (sin repetir; la más reciente va primero).
  Future<void> add(Song s) async {
    if (s.isRadio || s.title.isEmpty) return;
    await _load();
    final l = label(s);
    _items
      ..remove(l)
      ..insert(0, l);
    if (_items.length > max) _items.removeRange(max, _items.length);
    try {
      final sp = await Prefs.get();
      await sp.setString(_key, jsonEncode(_items));
    } catch (e) {
      AppLog.w('skip_memory', e);
    }
  }

  /// Las [n] más recientes.
  Future<List<String>> recent({int n = 15}) async {
    await _load();
    return _items.take(n).toList();
  }

  /// Para las pruebas.
  void resetForTest() {
    _items.clear();
    _loaded = true;
  }
}
