import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/skipped_repository.dart';

export '../../data/repositories/skipped_repository.dart'
    show SkippedRepository, skippedRepositoryProvider;

/// Lo que muestra «Versiones reemplazadas».
@immutable
class SkippedState {
  final int total;

  /// Una línea por canción (la más reciente primero), con cuántas
  /// versiones se cambiaron si son varias.
  final List<String> saved;

  /// Guardadas antes de que la app anotara el nombre.
  final int unnamed;
  final List<String> session;
  const SkippedState(this.total, this.saved, this.unnamed, this.session);

  bool get empty => total == 0 && session.isEmpty;

  static SkippedState from(int total, List<String> names, List<String> session) {
    final counts = <String, int>{};
    for (final v in names.reversed) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
    return SkippedState(
      total,
      [
        for (final e in counts.entries)
          e.value > 1 ? '${e.key}  (${e.value} versiones)' : e.key,
      ],
      total - names.length,
      session,
    );
  }
}

class SkippedViewModel extends Notifier<SkippedState> {
  @override
  SkippedState build() {
    final r = ref.watch(skippedRepositoryProvider);
    return SkippedState.from(r.total, r.names(), r.session());
  }

  /// «Olvidar todas»: vuelven a salir en búsquedas e intenta reproducirlas.
  Future<void> clear() async {
    await ref.read(skippedRepositoryProvider).clear();
    if (ref.mounted) ref.invalidateSelf();
  }
}

final skippedViewModelProvider =
    NotifierProvider.autoDispose<SkippedViewModel, SkippedState>(
        SkippedViewModel.new);
