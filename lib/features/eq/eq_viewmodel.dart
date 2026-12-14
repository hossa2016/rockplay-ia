import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/eq_repository.dart';

export '../../data/repositories/eq_repository.dart'
    show EqRepository, EqSnapshot, EqSuggestion;

/// ViewModel del ecualizador: refleja el servicio y le pasa las acciones.
class EqViewModel extends Notifier<EqSnapshot> {
  EqRepository get repo => ref.read(eqRepositoryProvider);

  @override
  EqSnapshot build() {
    final r = ref.watch(eqRepositoryProvider);
    void changed() {
      if (ref.mounted) state = r.read();
    }

    r.changes.addListener(changed);
    ref.onDispose(() => r.changes.removeListener(changed));
    final s = r.read();
    // Sin sugerencia, o una que no es de este modo: se pide de nuevo.
    if ((s.suggestion == null ||
            !r.visiblePresets.contains(s.suggestion!.preset)) &&
        !s.suggesting) {
      unawaited(Future<void>.microtask(r.suggestCurrent));
    }
    return s;
  }

  List<String> get presets => repo.visiblePresets;
  List<String> get labels => repo.bandLabels;

  /// Qué dice la línea de estado según lo que respondió el reproductor.
  static String statusText(String status) {
    switch (status) {
      case 'activo':
        return 'Activo en las canciones de YouTube y en la radio';
      case 'plano':
        return 'Activo y plano: el sonido pasa directo (ahorra batería)';
      case 'apagado':
        return 'Ecualizador apagado';
      case 'esperando':
      case 'sin-video':
      case 'sin-reproductor':
      case '':
        return 'Se aplica cuando empiece a sonar una canción';
      case 'bloqueado':
      case 'sin-webaudio':
        return 'En las canciones de YouTube este celular no lo permite; en la radio sí funciona';
      default:
        return status.startsWith('error')
            ? 'No se pudo aplicar en YouTube (${status.substring(6).trim()})'
            : status;
    }
  }

  /// Mensaje tras medir el ruido (null = sin micrófono).
  static String noiseMessage(double? db, double level) => db == null
      ? 'No pude usar el micrófono.'
      : 'Listo: ruido de ${db.round()} dB, compensación ${(level * 100).round()} %.';

  void setEnabled(bool v) => repo.setEnabled(v);
  void setAuto(bool v) => repo.setAuto(v);
  Future<void> setPerDevice(bool v) => repo.setPerDevice(v);
  void applyPreset(String name) => repo.applyPreset(name);
  void setGain(int band, double db) => repo.setGain(band, db);
  void clearNoise() => repo.clearNoise();
  Future<void> setAutoNoise(bool v) => repo.setAutoNoise(v);
  Future<void> suggestCurrent() => repo.suggestCurrent();

  Future<String> measureNoise() async {
    final db = await repo.measureNoise();
    return noiseMessage(db, repo.read().noiseLevel);
  }
}

final eqViewModelProvider =
    NotifierProvider.autoDispose<EqViewModel, EqSnapshot>(EqViewModel.new);
