import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/app_log.dart';
import '../../services/cut_diag.dart';
import '../../services/music_mode.dart';

/// Lo que «Registro de errores» necesita: las líneas guardadas, borrarlas,
/// los datos del teléfono para el encabezado y el menú de compartir.
abstract interface class LogRepository {
  List<String> lines();
  Future<void> clear();

  /// Versión de la app, Android y modo, para el encabezado del reporte.
  Future<LogDevice> device();
  Future<void> share(String text);

  /// «Diagnóstico del corte»: anota con detalle al apagar la pantalla.
  ValueListenable<bool> get cutDiag;
  Future<void> setCutDiag(bool on);

  /// Trae lo último que anotó Android para el diagnóstico.
  Future<void> sync();
}

/// Datos del teléfono que van arriba del reporte.
class LogDevice {
  final String app, os, mode;
  /// Modelo, HyperOS, WebView y ahorro de batería (vacío si no se supo).
  final String extra;
  final DateTime now;
  const LogDevice(
      {required this.app,
      required this.os,
      required this.mode,
      required this.now,
      this.extra = ''});
}

class AppLogRepository implements LogRepository {
  @override
  List<String> lines() => AppLog.lines;

  @override
  Future<void> clear() => AppLog.clear();

  @override
  Future<LogDevice> device() async {
    var app = 'RockPlay IA';
    try {
      final p = await PackageInfo.fromPlatform();
      app = '${p.appName} ${p.version} (compilación ${p.buildNumber})';
    } catch (e) {
      AppLog.w('log_repository', e);
    }
    var extra = '';
    try {
      final m = await const MethodChannel('rockplay/capture')
          .invokeMapMethod<String, Object?>('deviceInfo');
      if (m != null) {
        String yes(Object? v) => v == true ? 'sí' : v == false ? 'no' : '?';
        extra = 'Equipo: ${m['model'] ?? '?'} · ${m['rom'] ?? ''}\n'
            'WebView: ${m['webview'] ?? '?'}\n'
            'Ahorro de batería: ${yes(m['powerSave'])} · '
            'Sin restricción de batería para la app: ${yes(m['ignoresBattery'])} · '
            'Segundo plano restringido: ${yes(m['bgRestricted'])}';
      }
    } catch (e) {
      AppLog.w('log_repository', e);
    }
    return LogDevice(
      extra: extra,
      app: app,
      os: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      mode: MusicModeService.general ? 'Pulso' : 'Rock',
      now: DateTime.now(),
    );
  }

  @override
  ValueListenable<bool> get cutDiag => CutDiag.on;

  @override
  Future<void> setCutDiag(bool on) => CutDiag.set(on);

  @override
  Future<void> sync() => CutDiag.pull();

  @override
  Future<void> share(String text) => SharePlus.instance
      .share(ShareParams(text: text, subject: 'Registro de RockPlay IA'));
}

final logRepositoryProvider =
    Provider<LogRepository>((ref) => AppLogRepository());
