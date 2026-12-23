import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';

import '../app_log.dart';
import 'app_database.dart';

typedef _Row = ({int ord, String body});

/// Lo que hay guardado de una clave.
class _Saved {
  _Saved(this.kind, this.rows);
  final String kind;
  final List<_Row> rows;
}

/// Guarda valores por clave en [AppDatabase], un elemento por fila, y al
/// cambiar una clave escribe solo las filas distintas.
///
/// Los valores son los mismos de SharedPreferences (texto o lista de textos):
/// quien los usa no nota la diferencia.
class RowStore {
  RowStore._(this._db);
  final AppDatabase _db;
  final Map<String, _Saved> _saved = <String, _Saved>{};

  /// Marca de que los archivos de antes ya se pasaron a la base.
  static const _doneKey = '_importado';
  static const _gap = 1 << 20;

  bool get imported => _saved.containsKey(_doneKey);

  /// Abre la base de [file]. Si está dañada la aparta (queda como
  /// «.danada») y empieza una vacía, que se vuelve a llenar con los archivos
  /// de respaldo. Null si no se pudo abrir: se sigue con los archivos.
  static Future<RowStore?> open(File file) async {
    for (var i = 0; i < 2; i++) {
      AppDatabase? db;
      try {
        file.parent.createSync(recursive: true);
        db = AppDatabase(NativeDatabase.createInBackground(file));
        // Con límite: la app no puede quedarse esperando la base al abrir.
        return await of(db).timeout(const Duration(seconds: 8));
      } on TimeoutException catch (err) {
        AppLog.w('db', err);
        unawaited(db?.close());
        return null;
      } catch (err) {
        AppLog.w('db', err);
        try {
          await db?.close();
        } catch (e) { AppLog.w('db', e); }
        if (damaged(err)) {
          try {
            _setAside(file);
          } catch (e) {
            AppLog.w('db', e);
            return null;
          }
        }
      }
    }
    return null;
  }

  /// Sobre una base ya abierta: lee todo a memoria.
  static Future<RowStore> of(AppDatabase db) async {
    final s = RowStore._(db);
    s._saved.addAll(await s._read());
    return s;
  }

  /// ¿El error dice que el archivo está dañado? (SQLITE_CORRUPT = 11,
  /// SQLITE_NOTADB = 26.) Otros fallos, como disco lleno, no la descartan.
  @visibleForTesting
  static bool damaged(Object err) {
    final m = RegExp(r'SqliteException\((\d+)\)').firstMatch('$err');
    final code = (int.tryParse(m?.group(1) ?? '') ?? 0) & 0xff;
    return code == 11 || code == 26;
  }

  static void _setAside(File file) {
    for (final end in const ['', '-wal', '-shm']) {
      final f = File('${file.path}$end');
      if (f.existsSync()) f.renameSync('${file.path}.danada$end');
    }
  }

  Future<Map<String, _Saved>> _read() async {
    final out = <String, _Saved>{
      for (final k in await _db.select(_db.savedKeys).get())
        k.name: _Saved(k.kind, <_Row>[]),
    };
    final items = await (_db.select(_db.savedItems)
          ..orderBy([(t) => OrderingTerm(expression: t.ord)]))
        .get();
    for (final r in items) {
      out[r.name]?.rows.add((ord: r.ord, body: r.body));
    }
    return out;
  }

  /// Todo lo guardado, con la forma de SharedPreferences.
  Map<String, Object> values() => _valuesOf(_saved);

  static Map<String, Object> _valuesOf(Map<String, _Saved> m) => {
        for (final e in m.entries)
          if (e.key != _doneKey)
            e.key: join(e.value.kind, [for (final r in e.value.rows) r.body]),
      };

  /// Pasa a la base los datos de los archivos, todo o nada: antes de darlo
  /// por hecho los vuelve a leer y comprueba que sean idénticos.
  Future<void> importAll(Map<String, Object> data) async {
    final before = Map.of(_saved);
    try {
      await _db.transaction(() async {
        for (final e in data.entries) {
          await _put(e.key, e.value);
        }
        await _put(_doneKey, '1');
        final got = _valuesOf(await _read());
        for (final e in data.entries) {
          if (!same(got[e.key], e.value)) {
            throw StateError('«${e.key}» no quedó igual en la base');
          }
        }
      });
    } catch (_) {
      _saved
        ..clear()
        ..addAll(before);
      rethrow;
    }
  }

  /// Guarda [value] (texto o lista de textos), o borra la clave si es null.
  Future<void> put(String key, Object? value) async {
    final before = _saved[key];
    try {
      await _db.transaction(
          () => value == null ? _delete(key) : _put(key, value));
    } catch (_) {
      // La transacción se deshizo: la memoria también.
      if (before == null) {
        _saved.remove(key);
      } else {
        _saved[key] = before;
      }
      rethrow;
    }
  }

  Future<void> _delete(String key) async {
    await (_db.delete(_db.savedItems)..where((t) => t.name.equals(key))).go();
    await (_db.delete(_db.savedKeys)..where((t) => t.name.equals(key))).go();
    _saved.remove(key);
  }

  Future<void> _put(String key, Object value) async {
    final (kind, parts) = split(value);
    final old = _saved[key];
    final change = Change.of(old?.rows ?? const [], parts);
    if (old?.kind != kind) {
      await _db.into(_db.savedKeys).insertOnConflictUpdate(
          SavedKeysCompanion.insert(name: key, kind: kind));
    }
    if (change.from != null) {
      await (_db.delete(_db.savedItems)
            ..where((t) =>
                t.name.equals(key) &
                t.ord.isBetweenValues(change.from!, change.to!)))
          .go();
    }
    if (change.added.isNotEmpty) {
      await _db.batch((b) => b.insertAll(_db.savedItems, [
            for (final r in change.added)
              SavedItemsCompanion.insert(name: key, ord: r.ord, body: r.body),
          ]));
    }
    _saved[key] = _Saved(kind, change.rows);
  }

  Future<void> close() => _db.close();

  /// Valor → tipo y elementos. Un texto que es un arreglo JSON se parte en
  /// sus elementos solo si al unirlos vuelve a dar exactamente el mismo.
  @visibleForTesting
  static (String, List<String>) split(Object value) {
    if (value is List<String>) return ('l', value);
    final s = value as String;
    final parts = _splitArray(s);
    if (parts != null && join('a', parts) == s) return ('a', parts);
    return ('s', [s]);
  }

  @visibleForTesting
  static Object join(String kind, List<String> parts) => switch (kind) {
        'l' => parts,
        'a' => '[${parts.join(',')}]',
        _ => parts.isEmpty ? '' : parts.first,
      };

  static bool same(Object? a, Object? b) =>
      a is List<String> && b is List<String> ? listEquals(a, b) : a == b;

  /// Elementos de primer nivel de un arreglo JSON, sin interpretarlos.
  static List<String>? _splitArray(String s) {
    if (s.length < 2 || s[0] != '[' || s[s.length - 1] != ']') return null;
    if (s.length == 2) return const [];
    final out = <String>[];
    var depth = 0, start = 1;
    var inText = false;
    for (var i = 1; i < s.length - 1; i++) {
      final c = s.codeUnitAt(i);
      if (inText) {
        if (c == 0x5c) {
          i++; // \ : el siguiente va tal cual
        } else if (c == 0x22) {
          inText = false;
        }
      } else if (c == 0x22) {
        inText = true;
      } else if (c == 0x5b || c == 0x7b) {
        depth++;
      } else if (c == 0x5d || c == 0x7d) {
        depth--;
        if (depth < 0) return null;
      } else if (c == 0x2c && depth == 0) {
        out.add(s.substring(start, i));
        start = i + 1;
      }
    }
    if (depth != 0 || inText) return null;
    out.add(s.substring(start, s.length - 1));
    return out;
  }
}

/// Qué filas cambian para pasar de unas filas guardadas a otros valores: lo
/// que es igual al principio y al final no se toca.
@visibleForTesting
class Change {
  Change._(this.rows, this.added, this.from, this.to);

  /// Cómo quedan todas las filas.
  final List<({int ord, String body})> rows;

  /// Filas nuevas.
  final List<({int ord, String body})> added;

  /// Orden de la primera y la última fila que se quitan (null: ninguna).
  final int? from, to;

  static Change of(List<({int ord, String body})> old, List<String> now) {
    final max = old.length < now.length ? old.length : now.length;
    var p = 0;
    while (p < max && old[p].body == now[p]) {
      p++;
    }
    var s = 0;
    while (s < max - p &&
        old[old.length - 1 - s].body == now[now.length - 1 - s]) {
      s++;
    }
    final n = now.length - p - s;
    final lo = p > 0 ? old[p - 1].ord : null;
    final hi = s > 0 ? old[old.length - s].ord : null;
    int Function(int)? at;
    if (lo != null && hi != null) {
      final step = (hi - lo) ~/ (n + 1);
      // Sin hueco en medio: se vuelve a numerar todo.
      if (n > 0 && step == 0) return _all(old, now);
      at = (i) => lo + step * (i + 1);
    } else if (hi != null) {
      at = (i) => hi - RowStore._gap * (n - i);
    } else {
      at = (i) => (lo ?? 0) + RowStore._gap * (i + 1);
    }
    final added = [for (var i = 0; i < n; i++) (ord: at(i), body: now[p + i])];
    final cut = old.length - p - s;
    return Change._(
      [...old.take(p), ...added, ...old.skip(old.length - s)],
      added,
      cut == 0 ? null : old[p].ord,
      cut == 0 ? null : old[p + cut - 1].ord,
    );
  }

  static Change _all(List<({int ord, String body})> old, List<String> now) {
    final rows = [
      for (var i = 0; i < now.length; i++)
        (ord: RowStore._gap * (i + 1), body: now[i])
    ];
    return Change._(rows, rows, old.first.ord, old.last.ord);
  }
}
