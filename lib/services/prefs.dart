import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_log.dart';
import 'pref_keys.dart';

/// Punto único para los ajustes guardados en el teléfono.
///
/// Antes cada pantalla pedía su propia copia (95 lugares). Ahora todas
/// comparten una sola, que se abre una vez y queda en memoria.
///
/// Los datos grandes (historial, escuchas, cola, listas, favoritos, chat,
/// conciertos) van en archivos propios: SharedPreferences reescribe su
/// archivo COMPLETO en cada cambio, y con ellos dentro pesaba 1–2 MB. Para
/// el resto de la app no cambia nada (mismas claves, misma copia de
/// seguridad): [HybridPrefs] decide dónde se guarda cada clave.
class Prefs {
  Prefs._();
  static Future<SharedPreferences>? _f;
  static SharedPreferences? _sp;

  /// La copia compartida (se abre la primera vez).
  static Future<SharedPreferences> get() => _f ??= () async {
        final sp = await SharedPreferences.getInstance();
        Directory? dir;
        try {
          final base = await getApplicationSupportDirectory();
          dir = Directory('${base.path}/prefs_big');
        } catch (err) { AppLog.w('prefs', err); }
        final h = dir == null ? null : await HybridPrefs.open(sp, dir);
        return _sp = h ?? sp;
      }();

  /// Ya abierta, sin esperar (null si todavía no).
  static SharedPreferences? get now => _sp;
}

/// SharedPreferences con las claves grandes en archivos aparte.
class HybridPrefs implements SharedPreferences {
  HybridPrefs._(this._sp, this._dir);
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

  static Future<HybridPrefs?> open(SharedPreferences sp, Directory dir) async {
    try {
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final h = HybridPrefs._(sp, dir);
      // Lo ya guardado en archivos.
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.uri.pathSegments.last;
        if (!name.endsWith('.json')) continue;
        final key = name.substring(0, name.length - 5);
        try {
          final j = jsonDecode(await f.readAsString());
          if (j is Map && j['t'] == 'l' && j['v'] is List) {
            h._big[key] = (j['v'] as List).map((e) => '$e').toList();
          } else if (j is Map && j['v'] is String) {
            h._big[key] = j['v'] as String;
          }
        } catch (err) { AppLog.w('prefs', err); }
      }
      // Migración: lo grande que sigue en SharedPreferences pasa a archivo.
      for (final key in sp.getKeys().where(isBig).toList()) {
        final v = sp.get(key);
        if (v is String || v is List) {
          final value = v is List ? v.map((e) => '$e').toList() : v!;
          await h._writeFile(key, value);
          h._big[key] = value;
        }
        await sp.remove(key);
      }
      return h;
    } catch (err) {
      AppLog.w('prefs', err);
      return null; // sin archivos: se sigue con SharedPreferences
    }
  }

  File _file(String key) => File('${_dir.path}/$key.json');

  Future<void> _writeFile(String key, Object value) async {
    final tmp = File('${_dir.path}/$key.json.tmp');
    final body = value is List<String>
        ? jsonEncode({'t': 'l', 'v': value})
        : jsonEncode({'t': 's', 'v': value});
    await tmp.writeAsString(body, flush: true);
    await tmp.rename(_file(key).path);
  }

  /// Escrituras de una misma clave en orden (la última gana).
  Future<bool> _put(String key, Object value) {
    _big[key] = value;
    final prev = _writing[key] ?? Future<void>.value();
    final next = prev.then((_) {
      final cur = _big[key];
      if (cur == null) return Future<void>.value();
      return _writeFile(key, cur);
    }).catchError((Object _) {});
    _writing[key] = next;
    return next.then((_) => true);
  }

  Future<bool> _del(String key) {
    _big.remove(key);
    final prev = _writing[key] ?? Future<void>.value();
    final next = prev.then((_) async {
      final f = _file(key);
      if (f.existsSync()) await f.delete();
    }).catchError((Object _) {});
    _writing[key] = next;
    return next.then((_) => true);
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
