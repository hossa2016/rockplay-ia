import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_log.dart';
import 'db/row_store.dart';
import 'pref_keys.dart';

/// Punto único para los ajustes guardados en el teléfono.
///
/// Antes cada pantalla pedía su propia copia (95 lugares). Ahora todas
/// comparten una sola, que se abre una vez y queda en memoria.
///
/// Los datos grandes (historial, escuchas, cola, listas, favoritos, chat,
/// conciertos) van en la base de datos ([RowStore]), un elemento por fila:
/// SharedPreferences reescribe su archivo COMPLETO en cada cambio, y con ellos
/// dentro pesaba 1–2 MB. Para el resto de la app no cambia nada (mismas
/// claves, misma copia de seguridad): [HybridPrefs] decide dónde se guarda
/// cada clave.
class Prefs {
  Prefs._();
  static Future<SharedPreferences>? _f;
  static SharedPreferences? _sp;

  /// La copia compartida (se abre la primera vez).
  static Future<SharedPreferences> get() => _f ??= () async {
        final sp = await SharedPreferences.getInstance();
        Directory? dir;
        RowStore? rows;
        try {
          final base = await getApplicationSupportDirectory();
          dir = Directory('${base.path}/prefs_big');
          rows = await RowStore.open(File('${base.path}/db/rockplay.db'));
        } catch (err) { AppLog.w('prefs', err); }
        final h =
            dir == null ? null : await HybridPrefs.open(sp, dir, rows: rows);
        return _sp = h ?? sp;
      }();

  /// Pone al día los archivos de respaldo de la base (al arrancar).
  static Future<void> backup() async {
    final sp = await get();
    if (sp is HybridPrefs) await sp.backup();
  }

  /// Ya abierta, sin esperar (null si todavía no).
  static SharedPreferences? get now => _sp;
}

/// SharedPreferences con las claves grandes en la base de datos.
///
/// Los archivos de `prefs_big` (donde vivían antes) quedan de respaldo:
/// [backup] los pone al día en cada arranque, y de ahí se recupera todo si la
/// base se daña. Si la base no abre, la app trabaja sobre esos archivos y
/// marca lo que cambió («.nuevo») para pasarlo a la base la próxima vez.
class HybridPrefs implements SharedPreferences {
  HybridPrefs._(this._sp, this._dir);
  RowStore? _rows;
  final SharedPreferences _sp;
  final Directory _dir;
  final Map<String, Object> _big = <String, Object>{};
  final Map<String, Future<void>> _writing = <String, Future<void>>{};

  /// Claves que van a archivo (cada modo tiene su «g_» de Pulso).
  static const Set<String> _bigBase = {
    PrefKeys.plays,
    PrefKeys.queue,
    PrefKeys.playlists,
    PrefKeys.favorites,
    PrefKeys.history,
    'assistant_chat_v1',
    'concerts_cache_v1',
    'concerts_cache_general_v1',
  };

  @visibleForTesting
  static bool isBig(String key) =>
      _bigBase.contains(key) ||
      (key.startsWith('g_') && _bigBase.contains(key.substring(2)));

  static Future<HybridPrefs?> open(SharedPreferences sp, Directory dir,
      {RowStore? rows}) async {
    try {
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final h = HybridPrefs._(sp, dir);
      if (rows != null && rows.imported) {
        h._rows = rows;
        h._big.addAll(rows.values());
        await h._takeNewer();
      } else {
        await h._readFiles();
      }
      // Migración: lo grande que sigue en SharedPreferences sale de allí.
      for (final key in sp.getKeys().where(isBig).toList()) {
        final v = sp.get(key);
        if (v is String || v is List) {
          final value = v is List ? v.map((e) => '$e').toList() : v!;
          h._big[key] = value;
          if (h._rows == null) {
            await h._writeFile(key, value);
          } else {
            await h._save(key);
          }
        }
        await sp.remove(key);
      }
      if (rows != null && h._rows == null) await h._import(rows);
      return h;
    } catch (err) {
      AppLog.w('prefs', err);
      return null; // sin archivos: se sigue con SharedPreferences
    }
  }

  /// Lee los archivos de `prefs_big`.
  Future<void> _readFiles() async {
    for (final f in _dir.listSync().whereType<File>().toList()) {
      final name = f.uri.pathSegments.last;
      if (!name.endsWith('.json')) continue;
      final key = name.substring(0, name.length - 5);
      try {
        final v = await _readFile(key);
        if (v != null) _big[key] = v;
      } catch (err) {
        AppLog.w('prefs', err);
        // Ilegible: se aparta, no se borra.
        await f.rename('${f.path}.danado');
      }
    }
  }

  Future<Object?> _readFile(String key) async {
    final f = _file(key);
    if (!f.existsSync()) return null;
    final j = jsonDecode(await f.readAsString());
    if (j is Map && j['t'] == 'l' && j['v'] is List) {
      return (j['v'] as List).map((e) => '$e').toList();
    }
    if (j is Map && j['v'] is String) return j['v'] as String;
    throw const FormatException('archivo de ajustes sin valor');
  }

  /// Primera vez con la base: guarda una copia intacta de los archivos y
  /// pasa todo. Si algo falla se sigue con los archivos, como antes, y se
  /// vuelve a intentar en el próximo arranque.
  Future<void> _import(RowStore rows) async {
    try {
      final keep = Directory('${_dir.path}_antes_de_db');
      if (!keep.existsSync()) {
        // Con otro nombre hasta terminar: una copia a medias no cuenta.
        final tmp = Directory('${keep.path}.tmp');
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
        tmp.createSync();
        for (final f in _dir.listSync().whereType<File>()) {
          await f.copy('${tmp.path}/${f.uri.pathSegments.last}');
        }
        await tmp.rename(keep.path);
      }
      await rows.importAll(_big);
      _rows = rows;
      for (final f in _marks()) {
        await f.delete();
      }
    } catch (err) {
      AppLog.w('prefs', err);
    }
  }

  // --- Cambios hechos sin la base

  File _mark(String key) => File('${_dir.path}/$key.nuevo');

  List<File> _marks() => [
        for (final f in _dir.listSync().whereType<File>())
          if (f.path.endsWith('.nuevo')) f
      ];

  /// Lo que se guardó en archivos porque la base falló pasa a la base.
  Future<void> _takeNewer() async {
    for (final f in _marks()) {
      final name = f.uri.pathSegments.last;
      final key = name.substring(0, name.length - '.nuevo'.length);
      try {
        final v = await _readFile(key);
        await _rows!.put(key, v);
        if (v == null) {
          _big.remove(key);
        } else {
          _big[key] = v;
        }
        await f.delete();
      } catch (err) { AppLog.w('prefs', err); }
    }
  }

  /// Escribe el valor actual de [key] donde toca.
  Future<void> _save(String key) async {
    final v = _big[key];
    final rows = _rows;
    if (rows != null) {
      try {
        await rows.put(key, v);
        final m = _mark(key);
        if (m.existsSync()) await m.delete();
        return;
      } catch (err) { AppLog.w('prefs', err); }
    }
    // Sin base (o falló): al archivo, y queda marcado como lo más nuevo.
    if (v == null) {
      final f = _file(key);
      if (f.existsSync()) await f.delete();
    } else {
      await _writeFile(key, v);
    }
    await _mark(key).writeAsString('');
  }

  /// Pone al día los archivos de respaldo con lo que hay en la base (solo
  /// los que cambiaron).
  Future<void> backup() async {
    if (_rows == null) return;
    for (final key in {
      ..._big.keys,
      for (final f in _dir.listSync().whereType<File>())
        if (f.path.endsWith('.json'))
          f.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), ''),
    }) {
      // En la fila de escrituras de la clave: no se cruza con un cambio.
      await _queue(key, () async {
        final v = _big[key];
        final f = _file(key);
        if (v == null) {
          if (f.existsSync()) await f.delete();
          return;
        }
        final body = _encode(v);
        if (f.existsSync() && await f.readAsString() == body) return;
        await _writeFile(key, v);
      });
    }
  }

  File _file(String key) => File('${_dir.path}/$key.json');

  Future<void> _writeFile(String key, Object value) async {
    final tmp = File('${_dir.path}/$key.json.tmp');
    await tmp.writeAsString(_encode(value), flush: true);
    await tmp.rename(_file(key).path);
  }

  static String _encode(Object value) => value is List<String>
      ? jsonEncode({'t': 'l', 'v': value})
      : jsonEncode({'t': 's', 'v': value});

  /// Escrituras de una misma clave en orden (la última gana).
  Future<void> _queue(String key, Future<void> Function() job) {
    final prev = _writing[key] ?? Future<void>.value();
    return _writing[key] = prev
        .then((_) => job())
        .catchError((Object err) => AppLog.w('prefs', err));
  }

  Future<bool> _put(String key, Object value) {
    _big[key] = value;
    return _queue(key, () => _save(key)).then((_) => true);
  }

  Future<bool> _del(String key) {
    _big.remove(key);
    return _queue(key, () => _save(key)).then((_) => true);
  }

  @override
  Set<String> getKeys() => {..._sp.getKeys(), ..._big.keys};

  @override
  Object? get(String key) => isBig(key) ? _big[key] : _sp.get(key);

  @override
  bool? getBool(String key) => _sp.getBool(key);

  @override
  int? getInt(String key) => _sp.getInt(key);

  @override
  double? getDouble(String key) => _sp.getDouble(key);

  @override
  String? getString(String key) {
    if (!isBig(key)) return _sp.getString(key);
    final v = _big[key];
    return v is String ? v : null;
  }

  @override
  bool containsKey(String key) =>
      isBig(key) ? _big.containsKey(key) : _sp.containsKey(key);

  @override
  List<String>? getStringList(String key) {
    if (!isBig(key)) return _sp.getStringList(key);
    final v = _big[key];
    return v is List<String> ? List<String>.of(v) : null;
  }

  @override
  Future<bool> setBool(String key, bool value) => _sp.setBool(key, value);

  @override
  Future<bool> setInt(String key, int value) => _sp.setInt(key, value);

  @override
  Future<bool> setDouble(String key, double value) =>
      _sp.setDouble(key, value);

  @override
  Future<bool> setString(String key, String value) =>
      isBig(key) ? _put(key, value) : _sp.setString(key, value);

  @override
  Future<bool> setStringList(String key, List<String> value) => isBig(key)
      ? _put(key, List<String>.of(value))
      : _sp.setStringList(key, value);

  @override
  Future<bool> remove(String key) =>
      isBig(key) ? _del(key) : _sp.remove(key);

  @override
  // ignore: deprecated_member_use
  Future<bool> commit() async => true;

  @override
  Future<bool> clear() async {
    for (final k in _big.keys.toList()) {
      await _del(k);
    }
    return _sp.clear();
  }

  @override
  Future<void> reload() => _sp.reload();
}
