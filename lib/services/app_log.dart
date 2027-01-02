import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Registro de errores de la app (antes los fallos se tragaban en silencio).
///
/// Guarda las últimas 300 líneas en memoria y las vuelca a un archivo
/// (`rockplay_log.txt`) cuando hay errores, para poder verlas o compartirlas
/// desde Ajustes › Registro de errores. No sale del teléfono por sí solo.
class AppLog {
  AppLog._();

  static const int _max = 500;
  static final List<String> _lines = [];
  static Timer? _flush;

  // Para juntar avisos repetidos seguidos en una sola línea («×N»).
  static String _lastKey = '';
  static String _lastLine = '';
  static int _repeat = 1;

  static String _stamp() {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  /// Las URL van sin «?…»: las de googlevideo traen la IP del teléfono y
  /// el registro se envía por chat.
  /// También se tapan las claves (Gemini, Groq, Tavily, Apify, «Bearer»),
  /// los códigos para compartir claves o listas y los tokens de Pogo y
  /// Cast que van en la ruta: el registro se manda por WhatsApp.
  static String clean(String msg) => msg
      .replaceAllMapped(
          RegExp(r'(https?://[^\s?#]+)\?[^\s]*'), (m) => '${m.group(1)}?…')
      .replaceAll(RegExp(r'AIza[0-9A-Za-z_\-]{20,}'), 'AIza…')
      .replaceAll(RegExp(r'gsk_[0-9A-Za-z]{16,}'), 'gsk_…')
      .replaceAll(RegExp(r'tvly-[0-9A-Za-z\-]{10,}'), 'tvly-…')
      .replaceAll(RegExp(r'apify_api_[0-9A-Za-z]{10,}'), 'apify_api_…')
      .replaceAll(RegExp(r'Bearer\s+\S+', caseSensitive: false), 'Bearer …')
      .replaceAllMapped(RegExp(r'\b(rp[kl][0-9])\.[A-Za-z0-9_\-]{12,}'),
          (m) => '${m.group(1)}.…')
      .replaceAllMapped(
          RegExp(r'(https?://\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?/(?:c/)?)[A-Za-z0-9_\-]{12,}'),
          (m) => '${m.group(1)}…')
      .replaceAll(RegExp(r'[A-Za-z0-9_\-]{40,}'), '…');

  static void _add(String level, String tag, String msg) {
    msg = clean(msg);
    final key = '$level|$tag|$msg';
    if (key == _lastKey &&
        _lines.isNotEmpty &&
        _lines.last.startsWith(_lastLine)) {
      // Mismo aviso otra vez: se cuenta en la línea anterior.
      _repeat++;
      _lines[_lines.length - 1] = '$_lastLine (×$_repeat)';
    } else {
      final line = '${_stamp()} $level [$tag] $msg';
      _lastKey = key;
      _lastLine = line;
      _repeat = 1;
      _lines.add(line);
      if (_lines.length > _max) _lines.removeRange(0, _lines.length - _max);
      if (kDebugMode) debugPrint(line);
    }
    // Los errores se guardan enseguida; los avisos, en tandas.
    if (level == 'E') {
      _flush?.cancel();
      _flush = Timer(const Duration(seconds: 2), save);
    } else if (level == 'W' && !(_flush?.isActive ?? false)) {
      _flush = Timer(const Duration(seconds: 15), save);
    } else if (level == 'I' && !(_flush?.isActive ?? false)) {
      // También lo informativo (pausas, audífonos, red, vigilante): si
      // HyperOS cierra la app, esas líneas son las que explican el corte.
      _flush = Timer(const Duration(seconds: 5), save);
    }
  }

  /// Información útil (por ejemplo, qué proveedor de IA respondió).
  static void i(String tag, String msg) => _add('I', tag, msg);

  /// Algo falló pero la app siguió (sin conexión, un dato raro, un permiso
  /// negado...). Antes estos fallos se tragaban sin dejar rastro.
  static void w(String tag, Object error) {
    var msg = '$error'.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (msg.length > 240) msg = '${msg.substring(0, 240)}…';
    _add('W', tag, msg);
  }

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
    _lastKey = '';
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
