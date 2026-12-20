import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'prefs.dart';

/// «Diagnóstico del corte»: mientras está encendido, anota al milisegundo
/// lo que pasa cuando se apaga la pantalla con la app abierta, para
/// encontrar por qué el video se pausa 1–2 s.
///
/// Junta tres fuentes en el Registro de errores (etiqueta «corte»):
/// - Flutter: el ciclo de la app, el reproductor de YouTube, las pausas.
/// - Android (MainActivity): onPause/onStop, foco de la ventana, pantalla.
/// - La página de YouTube: eventos de «oculta» y del elemento de video.
/// No cambia cómo suena nada: solo anota. Apagado por defecto.
class CutDiag {
  CutDiag._();

  static const String _key = 'cut_diag_on';
  static const MethodChannel _ch = MethodChannel('rockplay/capture');
  static final ValueNotifier<bool> on = ValueNotifier<bool>(false);
  static Timer? _pull;

  static Future<void> load() async {
    try {
      final p = await Prefs.get();
      on.value = p.getBool(_key) ?? false;
    } catch (e) {
      AppLog.w('cut_diag', e);
    }
    await _apply();
  }

  static Future<void> set(bool v) async {
    on.value = v;
    try {
      final p = await Prefs.get();
      await p.setBool(_key, v);
    } catch (e) {
      AppLog.w('cut_diag', e);
    }
    if (v) _write(DateTime.now(), 'app', '— diagnóstico encendido —');
    await _apply();
    if (!v) AppLog.i('corte', '— diagnóstico apagado —');
  }

  static Future<void> _apply() async {
    try {
      await _ch.invokeMethod<bool>('diag', {'on': on.value});
    } catch (e) {
      AppLog.w('cut_diag', e);
    }
    _pull?.cancel();
    _pull = on.value
        ? Timer.periodic(const Duration(seconds: 2), (_) => unawaited(pull()))
        : null;
  }

  /// «14:02:31.457».
  static String stamp(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}.'
        '${d.millisecond.toString().padLeft(3, '0')}';
  }

  static void _write(DateTime at, String src, String msg) =>
      AppLog.i('corte', '${stamp(at)} $src: $msg');

  /// Anota algo de Flutter (si el diagnóstico está encendido).
  static void log(String src, String msg) {
    if (on.value) _write(DateTime.now(), src, msg);
  }

  /// Trae lo que anotaron Android y la página de YouTube.
  static Future<void> pull() async {
    if (!on.value) return;
    try {
      final l = await _ch.invokeListMethod<String>('diagEvents') ?? const [];
      for (final e in l) {
        final i = e.indexOf('|');
        final ms = i > 0 ? int.tryParse(e.substring(0, i)) : null;
        if (ms == null) continue;
        AppLog.i('corte', '${stamp(DateTime.fromMillisecondsSinceEpoch(ms))} ${e.substring(i + 1)}');
      }
    } catch (e) {
      AppLog.w('cut_diag', e);
    }
  }
}
