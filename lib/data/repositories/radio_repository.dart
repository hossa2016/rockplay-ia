import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/music_mode.dart';
import '../../services/playback_ui.dart';
import '../../services/radio_service.dart';

export '../../services/radio_service.dart' show RadioStation;

/// Radio en vivo: buscar emisoras, guardarlas, ordenarlas y las recientes.
abstract interface class RadioRepository {
  /// Avisa cuando cambian las guardadas o las recientes.
  Listenable get changes;
  Future<List<RadioStation>> saved();
  Future<List<RadioStation>> recent();
  Future<List<RadioStation>> search(String query, {required bool colombiaOnly});
  Future<void> save(RadioStation s);
  Future<void> remove(String id);
  Future<void> move(int from, int to);

  /// Emisora agregada a mano con su enlace.
  RadioStation custom(String name, String url);

  /// Lo que suena, si suena y el último error (para la tarjeta activa).
  ValueListenable<Song?> get song;
  ValueListenable<bool> get playing;
  ValueListenable<String?> get error;

  /// Modo general (Pulso) o rock: cambia el título de la lista.
  bool get general;
}

class AppRadioRepository implements RadioRepository {
  const AppRadioRepository();
  RadioService get _svc => RadioService.instance;

  @override
  Listenable get changes => Listenable.merge([_svc.revision, _svc.lastChanged]);

  @override
  Future<List<RadioStation>> saved() => _svc.saved();

  @override
  Future<List<RadioStation>> recent() => _svc.recent();

  @override
  Future<List<RadioStation>> search(String query, {required bool colombiaOnly}) =>
      _svc.search(query, colombiaOnly: colombiaOnly);

  @override
  Future<void> save(RadioStation s) => _svc.save(s);

  @override
  Future<void> remove(String id) => _svc.remove(id);

  @override
  Future<void> move(int from, int to) => _svc.move(from, to);

  @override
  RadioStation custom(String name, String url) => _svc.custom(name, url);

  @override
  ValueListenable<Song?> get song => PlaybackUi.instance.song;

  @override
  ValueListenable<bool> get playing => PlaybackUi.instance.playing;

  @override
  ValueListenable<String?> get error => PlaybackUi.instance.error;

  @override
  bool get general => MusicModeService.general;
}

final radioRepositoryProvider =
    Provider<RadioRepository>((ref) => const AppRadioRepository());
