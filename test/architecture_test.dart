// Reglas de arquitectura que se revisan solas (auditoría A1/A7).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Archivo → archivos de lib/ que importa (los `part` cuentan como su dueño).
Map<String, Set<String>> _graph() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => f.path.replaceAll('\\', '/'))
      .toList();
  final owner = <String, String>{};
  final partOf = RegExp(r"^part of '([^']+)';", multiLine: true);
  for (final f in files) {
    final m = partOf.firstMatch(File(f).readAsStringSync());
    if (m != null) owner[f] = _resolve(f, m.group(1)!);
  }
  String own(String f) => owner[f] ?? f;
  final imp = RegExp(r"^import '([^']+)'", multiLine: true);
  final g = <String, Set<String>>{};
  for (final f in files) {
    final from = own(f);
    g.putIfAbsent(from, () => <String>{});
    for (final m in imp.allMatches(File(f).readAsStringSync())) {
      final u = m.group(1)!;
      String? to;
      if (u.startsWith('package:rockplay/')) {
        to = 'lib/${u.substring('package:rockplay/'.length)}';
      } else if (!u.startsWith('package:') && !u.startsWith('dart:')) {
        to = _resolve(f, u);
      }
      if (to != null) g[from]!.add(own(to));
    }
  }
  return g;
}

String _resolve(String from, String rel) {
  final parts = from.split('/')..removeLast();
  for (final p in rel.split('/')) {
    if (p == '..') {
      parts.removeLast();
    } else if (p != '.') {
      parts.add(p);
    }
  }
  return parts.join('/');
}

void main() {
  test('no hay ciclos de imports en lib/', () {
    final g = _graph();
    // Tarjan: componentes fuertemente conexos de más de un archivo.
    var n = 0;
    final idx = <String, int>{}, low = <String, int>{};
    final stack = <String>[], on = <String>{};
    final cycles = <List<String>>[];
    void visit(String v) {
      idx[v] = low[v] = n++;
      stack.add(v);
      on.add(v);
      for (final w in g[v] ?? const <String>{}) {
        if (!idx.containsKey(w)) {
          visit(w);
          low[v] = low[v]! < low[w]! ? low[v]! : low[w]!;
        } else if (on.contains(w)) {
          low[v] = low[v]! < idx[w]! ? low[v]! : idx[w]!;
        }
      }
      if (low[v] == idx[v]) {
        final comp = <String>[];
        String w;
        do {
          w = stack.removeLast();
          on.remove(w);
          comp.add(w);
        } while (w != v);
        if (comp.length > 1) cycles.add(comp..sort());
      }
    }

    for (final v in g.keys) {
      if (!idx.containsKey(v)) visit(v);
    }
    expect(cycles, isEmpty,
        reason: 'Ciclos de imports (rómpelos con core/ o inyectando):\n'
            '${cycles.map((c) => c.join(' ↔ ')).join('\n')}');
  });

  test('core/ no depende de pantallas ni de features', () {
    final g = _graph();
    final bad = [
      for (final e in g.entries)
        if (e.key.startsWith('lib/core/'))
          for (final t in e.value)
            if (t.startsWith('lib/screens/') || t.startsWith('lib/features/'))
              '${e.key} → $t'
    ];
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
