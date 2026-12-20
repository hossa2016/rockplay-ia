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

  /// Lo que va en el reporte: las últimas [max] líneas, la más reciente
  /// primero. Si WhatsApp o el pegado cortan el texto, se pierde lo viejo y
  /// no lo que acaba de pasar.
  static List<String> forReport(List<String> lines, {int max = 150}) =>
      lines.reversed.take(max).toList();

  /// Encabezado: versión, compilación, Android, modo y fecha.
  static String header(LogDevice d) => 'Reporte de ${d.app}\n'
      'Teléfono: ${d.os}\n'
      'Modo: ${d.mode}\n'
      'Fecha: ${d.now.toString().substring(0, 16)}\n'
      '----';

  static String report(LogDevice d, List<String> lines) =>
      '${header(d)}\n(lo más reciente primero)\n'
      '${forReport(lines).join('\n')}';
}

/// Lo que se ve en la pantalla.
@immutable
class LogState {
  final List<String> lines;
  final bool onlyErrors;
  const LogState({this.lines = const [], this.onlyErrors = false});

  int get errors => lines.where(LogLogic.isError).length;
  int get warnings => lines.where(LogLogic.isWarn).length;

  /// Lo más reciente arriba; con el filtro, solo los errores.
  List<String> get shown =>
      (onlyErrors ? lines.where(LogLogic.isError) : lines)
          .toList()
          .reversed
          .toList();

  LogState copyWith({List<String>? lines, bool? onlyErrors}) => LogState(
      lines: lines ?? this.lines, onlyErrors: onlyErrors ?? this.onlyErrors);
}

class LogViewModel extends Notifier<LogState> {
  LogRepository get _repo => ref.read(logRepositoryProvider);

  @override
  LogState build() =>
      LogState(lines: List.unmodifiable(ref.watch(logRepositoryProvider).lines()));

  void setOnlyErrors(bool v) => state = state.copyWith(onlyErrors: v);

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
    await _repo.share(LogLogic.report(await _repo.device(), lines));
  }

  Future<void> setCutDiag(bool on) async {
    await _repo.setCutDiag(on);
    if (ref.mounted) state = state.copyWith(lines: List.unmodifiable(_repo.lines()));
  }
}

final logViewModelProvider =
    NotifierProvider.autoDispose<LogViewModel, LogState>(LogViewModel.new);
