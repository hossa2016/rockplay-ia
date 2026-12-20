import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/riff_repository.dart';
import '../../models/song.dart';

export '../../data/repositories/riff_repository.dart'
    show RiffRepository, RiffTree, RiffLink, riffRepositoryProvider;

/// El árbol de un artista; «Regenerar» lo borra y lo vuelve a pedir.
final riffTreeProvider = FutureProvider.autoDispose
    .family<RiffTree, String>((ref, artist) => ref.watch(riffRepositoryProvider).tree(artist));

class RiffLogic {
  RiffLogic._();

  /// Artistas del mix: la rama y al final el artista del árbol.
  static List<String> mixArtists(String artist, List<RiffLink> branch) =>
      [for (final e in branch) e.artist, if (branch.isNotEmpty) artist];

  static String source(String artist, String label) =>
      'Árbol del riff · $artist ($label)';
}

/// Acciones del árbol (regenerar y armar el mix).
class RiffActions {
  final Ref _ref;
  RiffActions(this._ref);

  RiffRepository get _repo => _ref.read(riffRepositoryProvider);

  Future<void> regenerate(String artist) async {
    await _repo.forget(artist);
    _ref.invalidate(riffTreeProvider(artist));
  }

  /// Arma el mix de una rama; vacío si no hay canciones.
  Future<List<Song>> mix(String artist, List<RiffLink> branch) async {
    final names = RiffLogic.mixArtists(artist, branch);
    if (names.isEmpty) return const [];
    return _repo.mix(names);
  }

  Future<void> play(List<Song> songs) => _repo.play(songs);
}

final riffActionsProvider = Provider.autoDispose<RiffActions>(RiffActions.new);
