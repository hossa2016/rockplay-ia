import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_log.dart';
import 'prefs.dart';
import 'stream_resolver.dart';

/// Lista de servidores de respaldo de YouTube (Invidious y Piped) que se
/// edita en GitHub, en config/fuentes.json, sin compilar otra versión.
///
/// Al abrir la app se usa la última lista buena guardada en el teléfono (o
/// la que trae el código, si nunca se bajó ninguna). Cada 6 horas, como
/// mucho, se baja la del repo en segundo plano; si llega mal escrita, se
/// ignora y se sigue con la anterior.
class SourceConfig {
  SourceConfig._();

  static const String url = 'https://raw.githubusercontent.com/'
      'hossa2016/rockplay-ia/main/config/fuentes.json';

  static const _dataKey = 'source_config_v1';
  static const _atKey = 'source_config_at';
  static const Duration _every = Duration(hours: 6);
  static const int _max = 30;

  static bool _started = false;

  /// Aplica la lista guardada y, si toca, baja la nueva en segundo plano.
  static Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      final sp = await Prefs.get();
      final saved = parse(sp.getString(_dataKey) ?? '');
      if (saved != null) _apply(saved);
      final at = sp.getInt(_atKey) ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - at;
      if (age >= _every.inMilliseconds || age < 0) unawaited(refresh());
    } catch (e, st) {
      AppLog.e('fuentes', e, st);
    }
  }

  /// Baja la lista del repo; true si llegó una válida y se aplicó.
  static Future<bool> refresh() async {
    try {
      final r =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) {
        AppLog.i('fuentes', 'no se pudo bajar la lista (HTTP ${r.statusCode})');
        return false;
      }
      final text = utf8.decode(r.bodyBytes);
      final cfg = parse(text);
      final sp = await Prefs.get();
      // Se marca la hora aunque llegue mal, para no reintentar en cada apertura.
      await sp.setInt(_atKey, DateTime.now().millisecondsSinceEpoch);
      if (cfg == null) {
        AppLog.i('fuentes', 'la lista del repo está mal escrita: se ignora');
        return false;
      }
      await sp.setString(_dataKey, text);
      _apply(cfg);
      AppLog.i('fuentes',
          'lista actualizada: ${cfg.invidious.length} Invidious, ${cfg.piped.length} Piped');
      return true;
    } catch (e) {
      AppLog.i('fuentes', 'sin conexión para bajar la lista: $e');
      return false;
    }
  }

  static void _apply(SourceList cfg) {
    StreamResolver.invidiousInstances
      ..clear()
      ..addAll(cfg.invidious);
    StreamResolver.pipedInstances
      ..clear()
      ..addAll(cfg.piped);
  }

  /// Lee y valida el JSON. Null si no sirve (mal escrito o sin ningún
  /// servidor válido). Público para las pruebas.
  static SourceList? parse(String text) {
    if (text.trim().isEmpty) return null;
    try {
      final j = jsonDecode(text);
      if (j is! Map) return null;
      final inv = _urls(j['invidious']);
      final piped = _urls(j['piped']);
      if (inv.isEmpty && piped.isEmpty) return null;
      return SourceList(inv, piped);
    } catch (err) {
      AppLog.w('source_config', err);
      return null;
    }
  }

  /// Solo direcciones https con dominio, sin repetir y sin barra final.
  static List<String> _urls(dynamic v) {
    if (v is! List) return const [];
    final out = <String>[];
    for (final e in v) {
      if (e is! String) continue;
      final s = e.trim().replaceAll(RegExp(r'/+$'), '');
      final u = Uri.tryParse(s);
      if (u == null || u.scheme != 'https' || !u.host.contains('.')) continue;
      if (u.hasQuery || u.hasFragment || u.userInfo.isNotEmpty) continue;
      if (!out.contains(s)) out.add(s);
      if (out.length >= _max) break;
    }
    return out;
  }
}

class SourceList {
  final List<String> invidious;
  final List<String> piped;
  const SourceList(this.invidious, this.piped);
}
