import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'app_log.dart';
import 'prefs.dart';

/// Datos grandes o que se escriben seguido, en archivos propios.
///
/// SharedPreferences reescribe su archivo COMPLETO (historial, cola,
/// listas…) en cada cambio: guardar el segundo de la canción cada 45 s o
/// cada canción de la radio reescribía 1–2 MB. Aquí cada clave es un
/// archivo pequeño, escrito de forma atómica (.tmp y luego renombrar).
class FileStore {
  FileStore._();
  static Future<Directory>? _dir;
  static final Map<String, String?> _mem = <String, String?>{};

  static Future<Directory> _d() => _dir ??= () async {
        final base = await getApplicationSupportDirectory();
        final d = Directory('${base.path}/store');
        if (!d.existsSync()) d.createSync(recursive: true);
        return d;
      }();

  /// Lee [key]. La primera vez trae el valor viejo de SharedPreferences y
  /// lo borra de allí.
  static Future<String?> read(String key) async {
    if (_mem.containsKey(key)) return _mem[key];
    String? v;
    try {
      final f = File('${(await _d()).path}/$key.json');
      if (f.existsSync()) {
        v = await f.readAsString();
      } else {
        final sp = await Prefs.get();
        v = sp.getString(key);
        if (v != null) {
          await _write(key, v);
          await sp.remove(key);
        }
      }
    } catch (e) {
      AppLog.w('file_store', e);
    }
    _mem[key] = v;
    return v;
  }

  static Future<void> write(String key, String value) async {
    _mem[key] = value;
    try {
      await _write(key, value);
    } catch (e) {
      AppLog.w('file_store', e);
    }
  }

  static Future<void> _write(String key, String value) async {
    final d = await _d();
    final tmp = File('${d.path}/$key.json.tmp');
    await tmp.writeAsString(value, flush: true);
    await tmp.rename('${d.path}/$key.json');
  }
}
