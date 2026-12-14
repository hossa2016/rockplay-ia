import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'app_log.dart';
import 'prefs.dart';

/// Aviso de versión nueva: una vez al día revisa en GitHub cuál es la
/// última compilación publicada («ultima») y, si es más nueva que la
/// instalada, la deja en [available] para que Inicio lo muestre.
class UpdateCheck {
  UpdateCheck._();
  static final UpdateCheck instance = UpdateCheck._();

  static const String apkUrl =
      'https://github.com/hossa2016/rockplay-ia/releases/download/ultima/RockPlayIA.apk';
  static const String _api =
      'https://api.github.com/repos/hossa2016/rockplay-ia/releases/tags/ultima';
  static const String _dayKey = 'update_check_day';
  static const String _seenKey = 'update_latest_build';
  static const String _closedKey = 'update_closed_build';

  /// Compilación nueva disponible (null = estás al día o se cerró el aviso).
  final ValueNotifier<int?> available = ValueNotifier<int?>(null);

  bool _started = false;

  /// Número de compilación en el título de la versión publicada
  /// («RockPlay IA v2.0.0 (compilación 255)»).
  static int? buildIn(String title) {
    final m = RegExp(r'compilaci[oó]n\s+(\d+)').firstMatch(title);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  /// Qué compilación avisar: la publicada si es más nueva que la instalada
  /// y no se cerró ya ese mismo aviso.
  static int? toShow({required int? latest, required int installed, int? closed}) {
    if (latest == null || latest <= installed) return null;
    if (closed != null && closed >= latest) return null;
    return latest;
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final info = await PackageInfo.fromPlatform();
      final installed = int.tryParse(info.buildNumber) ?? 0;
      final sp = await Prefs.get();
      var latest = sp.getInt(_seenKey);
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      if (sp.getString(_dayKey) != today) {
        final r = await http.get(Uri.parse(_api), headers: {
          'Accept': 'application/vnd.github+json',
        }).timeout(const Duration(seconds: 10));
        if (r.statusCode == 200) {
          final j = jsonDecode(r.body);
          final n = j is Map ? buildIn('${j['name'] ?? ''}') : null;
          if (n != null) {
            latest = n;
            await sp.setInt(_seenKey, n);
          }
          await sp.setString(_dayKey, today);
        }
      }
      available.value =
          toShow(latest: latest, installed: installed, closed: sp.getInt(_closedKey));
    } catch (e) {
      // Sin internet o GitHub no respondió: se intenta otro día.
      AppLog.w('update_check', e);
    }
  }

  /// «Cerrar»: no vuelve a avisar de esta compilación.
  Future<void> close() async {
    final n = available.value;
    available.value = null;
    if (n == null) return;
    try {
      await (await Prefs.get()).setInt(_closedKey, n);
    } catch (e) {
      AppLog.w('update_check', e);
    }
  }
}
