import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Registro de errores de la app (antes los fallos se tragaban en silencio).
///
/// Guarda las últimas 300 líneas en memoria y las vuelca a un archivo
/// (`rockplay_log.txt`) cuando hay errores, para poder verlas o compartirlas
/// desde Ajustes › Registro de errores. No sale del teléfono por sí solo.
class AppLog {
  AppLog._();

  static const int _max = 300;
  static final List<String> _lines = [];
  static Timer? _flush;

  static String _stamp() {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  static void _add(String level, String tag, String msg) {
    final line = '${_stamp()} $level [$tag] $msg';
    _lines.add(line);
    if (_lines.length > _max) _lines.removeRange(0, _lines.length - _max);
    if (kDebugMode) debugPrint(line);
    if (level == 'E') {
      _flush?.cancel();
      _flush = Timer(const Duration(seconds: 2), save);
    }
  }

  /// Información útil (por ejemplo, qué proveedor de IA respondió).
  static void i(String tag, String msg) => _add('I', tag, msg);

  /// Un error, con su traza si la hay (se recortan las primeras 6 líneas).
  static void e(String tag, Object error, [StackTrace? st]) {
    var msg = '$error';
    if (st != null) {
      final top = st.toString().split('\n').take(6).join('\n    ');
      msg = '$msg\n    $top';
    }
    _add('E', tag, msg);
  }

  static List<String> get lines => List.unmodifiable(_lines);

  static Future<File?> _file() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/rockplay_log.txt');
    } catch (_) {
      return null;
    }
  }

  /// Carga lo guardado en la sesión anterior (al arrancar).
  static Future<void> load() async {
    try {
      final f = await _file();
      if (f == null || !await f.exists()) return;
      final old = await f.readAsLines();
      _lines.insertAll(0, old.skip(old.length > _max ? old.length - _max : 0));
      if (_lines.length > _max) _lines.removeRange(0, _lines.length - _max);
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      final f = await _file();
      await f?.writeAsString(_lines.join('\n'));
    } catch (_) {}
  }

  static Future<void> clear() async {
    _lines.clear();
    await save();
  }

  /// Captura los errores no atrapados de Flutter y de Dart.
  static void install() {
    final prev = FlutterError.onError;
    FlutterError.onError = (details) {
      e('flutter', details.exception, details.stack);
      prev?.call(details);
    };
    PlatformDispatcher.instance.onError = (error, st) {
      e('dart', error, st);
      return true;
    };
  }
}
