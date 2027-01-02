import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/log_repository.dart';

export '../../data/repositories/log_repository.dart'
    show LogRepository, LogDevice, logRepositoryProvider;

/// Reglas puras del registro (sin Flutter ni servicios), con pruebas.
class LogLogic {
  LogLogic._();

  static bool isError(String l) => l.contains(' E [');
  static bool isWarn(String l) => l.contains(' W [');

  /// Etiquetas de la reproducción: pausas y su motivo, foco, audífonos,
  /// red, el video oculto, el vigilante y los saltos.
  static const playbackTags = [
    'audio', 'audio_handler', 'audio_handler_carga', 'audio_handler_cola',
    'audio_handler_vigilante', 'embed', 'embed_bridge', 'corte', 'cut_diag',
    'salto', 'red', 'net_state', 'vigilante', 'cast',
  ];

  static bool isPlayback(String l) {
    final m = RegExp(r' [IWE] \[([a-z_]+)\]').firstMatch(l);
    return m != null && playbackTags.contains(m.group(1));
  }

  /// Lo que va en el reporte: las últimas [max] líneas, la más reciente
  /// primero. Si WhatsApp o el pegado cortan el texto, se pierde lo viejo y
  /// no lo que acaba de pasar.
  static List<String> forReport(List<String> lines, {int max = 150}) =>
      lines.reversed.take(max).toList();

  /// Encabezado: versión, compilación, Android, modo y fecha.
  static String header(LogDevice d) => 'Reporte de ${d.app}\n'
      'Teléfono: ${d.os}\n'
      'Modo: ${d.mode}\n'
      '${d.extra.isEmpty ? '' : '${d.extra}\n'}'
      'Fecha: ${d.now.toString().substring(0, 16)}\n'
      '----';

  static String report(LogDevice d, List<String> lines) =>
      '${header(d)}\n(lo más reciente primero)\n'
      '${forReport(lines).join('\n')}';

  /// «Informe de reproducción»: los últimos 200 eventos de la música y,
  /// aparte, los 30 errores más recientes de lo demás.
  static String playbackReport(LogDevice d, List<String> lines) {
    final play = lines.where(isPlayback).toList();
    final other = lines.where((l) => !isPlayback(l) && isError(l)).toList();
    return '${header(d)}\n'
        '== Reproducción (lo más reciente primero) ==\n'
        '${forReport(play, max: 200).join('\n')}\n'
        '== Otros errores ==\n'
        '${forReport(other, max: 30).join('\n')}';
  }
}

/// Lo que se ve en la pantalla.
@immutable
class LogState {
  final List<String> lines;
  final bool onlyErrors;
  final bool onlyPlayback;
  const LogState(
      {this.lines = const [], this.onlyErrors = false, this.onlyPlayback = false});

  int get errors => lines.where(LogLogic.isError).length;
  int get warnings => lines.where(LogLogic.isWarn).length;

  /// Lo más reciente arriba; con el filtro, solo los errores.
  List<String> get shown =>
      lines
          .where((l) =>
              (!onlyErrors || LogLogic.isError(l)) &&
              (!onlyPlayback || LogLogic.isPlayback(l)))
          .toList()
          .reversed
          .toList();

  LogState copyWith({List<String>? lines, bool? onlyErrors, bool? onlyPlayback}) =>
      LogState(
          lines: lines ?? this.lines,
          onlyErrors: onlyErrors ?? this.onlyErrors,
          onlyPlayback: onlyPlayback ?? this.onlyPlayback);
}

class LogViewModel extends Notifier<LogState> {
  LogRepository get _repo => ref.read(logRepositoryProvider);

  @override
  LogState build() =>
      LogState(lines: List.unmodifiable(ref.watch(logRepositoryProvider).lines()));

  void setOnlyErrors(bool v) => state = state.copyWith(onlyErrors: v);
  void setOnlyPlayback(bool v) => state = state.copyWith(onlyPlayback: v);

  Future<void> clear() async {
    await _repo.clear();
    if (ref.mounted) state = state.copyWith(lines: List.unmodifiable(_repo.lines()));
  }

  /// Abre el menú de compartir con el reporte.
  /// Antes trae lo último anotado (el diagnóstico sigue escribiendo
  /// mientras la pantalla está abierta).
  Future<void> send() async {
    await _repo.sync();
    final lines = List<String>.unmodifiable(_repo.lines());
    if (ref.mounted) state = state.copyWith(lines: lines);
    final d = await _repo.device();
    // Con «Solo reproducción» va el informe de la música, con los datos
    // del teléfono que explican los cortes (ahorro de batería, WebView…).
    await _repo.share(state.onlyPlayback
        ? LogLogic.playbackReport(d, lines)
        : LogLogic.report(d, lines));
  }

  Future<void> setCutDiag(bool on) async {
    await _repo.setCutDiag(on);
    if (ref.mounted) state = state.copyWith(lines: List.unmodifiable(_repo.lines()));
  }
}

final logViewModelProvider =
    NotifierProvider.autoDispose<LogViewModel, LogState>(LogViewModel.new);
