import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/music_mode.dart';
import '../../services/pulso_prefs.dart';

export '../../services/music_mode.dart' show MusicMode;

/// Modo de música (solo rock o Pulso, de todo) y los gustos de Pulso.
abstract interface class ModeRepository {
  ValueListenable<MusicMode> get mode;
  Future<void> set(MusicMode m);

  ValueListenable<List<String>> get favGenres;
  List<String> get allGenres;
  Future<void> setGenres(List<String> g);

  /// Nombre de la emisora en Pulso.
  ValueListenable<String> get brand;
  Future<void> setBrand(String b);

  ValueListenable<String> get userName;
  Future<void> setUserName(String n);
}

class AppModeRepository implements ModeRepository {
  const AppModeRepository();

  @override
  ValueListenable<MusicMode> get mode => MusicModeService.mode;

  @override
  Future<void> set(MusicMode m) => MusicModeService.set(m);

  @override
  ValueListenable<List<String>> get favGenres => PulsoPrefs.favGenres;

  @override
  List<String> get allGenres => PulsoPrefs.allGenres;

  @override
  Future<void> setGenres(List<String> g) => PulsoPrefs.setGenres(g);

  @override
  ValueListenable<String> get brand => PulsoPrefs.brand;

  @override
  Future<void> setBrand(String b) => PulsoPrefs.setBrand(b);

  @override
  ValueListenable<String> get userName => PulsoPrefs.userName;

  @override
  Future<void> setUserName(String n) => PulsoPrefs.setUserName(n);
}

final modeRepositoryProvider =
    Provider<ModeRepository>((ref) => const AppModeRepository());
