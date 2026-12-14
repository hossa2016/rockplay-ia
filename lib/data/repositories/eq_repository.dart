import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/eq_service.dart';

export '../../services/eq_service.dart' show EqSuggestion;

/// Foto del ecualizador en un momento.
@immutable
class EqSnapshot {
  final bool enabled, auto, perDevice, autoNoise, suggesting;
  final String device, preset, embedStatus;
  final List<double> gains;
  final double noiseLevel;
  final EqSuggestion? suggestion;
  final Song? currentSong;
  const EqSnapshot({
    this.enabled = true,
    this.auto = false,
    this.perDevice = false,
    this.autoNoise = false,
    this.suggesting = false,
    this.device = '',
    this.preset = '',
    this.embedStatus = '',
    this.gains = const [],
    this.noiseLevel = 0,
    this.suggestion,
    this.currentSong,
  });
}

/// Todo lo que la pantalla del ecualizador necesita del servicio.
abstract class EqRepository {
  /// Avisa cada vez que algo cambia.
  Listenable get changes;
  EqSnapshot read();

  List<String> get visiblePresets;
  List<String> get bandLabels;

  void setEnabled(bool v);
  void setAuto(bool v);
  Future<void> setPerDevice(bool v);
  void applyPreset(String name);
  void setGain(int band, double db);
  Future<double?> measureNoise();
  void clearNoise();
  Future<void> setAutoNoise(bool v);
  Future<void> suggestCurrent();
}

class AppEqRepository implements EqRepository {
  EqService get _eq => EqService.instance;

  @override
  Listenable get changes => _eq;

  @override
  EqSnapshot read() => EqSnapshot(
        enabled: _eq.enabled,
        auto: _eq.auto,
        perDevice: _eq.perDevice,
        autoNoise: _eq.autoNoise,
        suggesting: _eq.suggesting,
        device: _eq.device,
        preset: _eq.preset,
        embedStatus: _eq.embedStatus,
        gains: List<double>.unmodifiable(_eq.gains),
        noiseLevel: _eq.noiseLevel,
        suggestion: _eq.suggestion,
        currentSong: _eq.currentSong,
      );

  @override
  List<String> get visiblePresets => EqService.visible;
  @override
  List<String> get bandLabels => EqService.labels;

  @override
  void setEnabled(bool v) => _eq.setEnabled(v);
  @override
  void setAuto(bool v) => _eq.setAuto(v);
  @override
  Future<void> setPerDevice(bool v) => _eq.setPerDevice(v);
  @override
  void applyPreset(String name) => _eq.applyPreset(name);
  @override
  void setGain(int band, double db) => _eq.setGain(band, db);
  @override
  Future<double?> measureNoise() => _eq.measureNoise();
  @override
  void clearNoise() => _eq.clearNoise();
  @override
  Future<void> setAutoNoise(bool v) => _eq.setAutoNoise(v);
  @override
  Future<void> suggestCurrent() => _eq.suggestCurrent();
}

final eqRepositoryProvider =
    Provider<EqRepository>((ref) => AppEqRepository());
