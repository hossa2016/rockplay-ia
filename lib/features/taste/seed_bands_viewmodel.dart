import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/seed_repository.dart';

export '../../data/repositories/seed_repository.dart'
    show SeedRepository, SeedGroup, seedRepositoryProvider;

/// Lo marcado y las bandas escritas a mano (las que no están en los grupos).
@immutable
class SeedState {
  /// Mínimo de bandas para que Tu mix funcione desde el primer día.
  static const min = 3;

  final Set<String> selected;
  final List<String> custom;
  const SeedState({this.selected = const {}, this.custom = const []});

  /// Cuántas faltan para el mínimo (0 o menos: ya se puede guardar).
  int get left => min - selected.length;
  String get button => left > 0 ? 'Elige $left más' : 'Listo (${selected.length})';
}

class SeedBandsViewModel extends Notifier<SeedState> {
  SeedRepository get _repo => ref.read(seedRepositoryProvider);
  late List<SeedGroup> groups;

  @override
  SeedState build() {
    groups = ref.watch(seedRepositoryProvider).groups();
    unawaited(_load());
    return const SeedState();
  }

  Future<void> _load() async {
    final saved = await _repo.load();
    if (!ref.mounted) return;
    final known = {for (final g in groups) ...g.artists};
    state = SeedState(
      selected: {...state.selected, ...saved},
      custom: [
        ...state.custom,
        for (final a in saved)
          if (!known.contains(a) && !state.custom.contains(a)) a,
      ],
    );
  }

  void toggle(String a, bool on) {
    final s = {...state.selected};
    on ? s.add(a) : s.remove(a);
    state = SeedState(selected: s, custom: state.custom);
  }

  /// Agrega una banda escrita a mano y la marca. false si estaba vacía.
  bool addCustom(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    state = SeedState(
      selected: {...state.selected, t},
      custom: state.custom.contains(t) ? state.custom : [...state.custom, t],
    );
    return true;
  }

  Future<void> save() => _repo.save(state.selected.toList());
}

final seedBandsViewModelProvider =
    NotifierProvider.autoDispose<SeedBandsViewModel, SeedState>(
        SeedBandsViewModel.new);
