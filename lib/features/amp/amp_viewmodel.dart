import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/amp_repository.dart';

export '../../data/repositories/amp_repository.dart'
    show AmpRepository, AmpTuner, ampRepositoryProvider;

/// Las perillas (null mientras cargan). Cada cambio se guarda enseguida.
class AmpViewModel extends Notifier<AmpTuner?> {
  @override
  AmpTuner? build() {
    final repo = ref.watch(ampRepositoryProvider);
    unawaited(repo.load().then((t) {
      if (ref.mounted && state == null) state = t;
    }));
    return null;
  }

  Future<void> set(AmpTuner t) async {
    state = t;
    await ref.read(ampRepositoryProvider).save(t);
  }

  /// «Ahora suena más a: …» (vacío con las perillas apagadas).
  String get soundsLike {
    final t = state;
    if (t == null || !t.enabled) return '';
    return 'Ahora suena más a: ${ref.read(ampRepositoryProvider).nearest(t).join(', ')}.';
  }
}

final ampViewModelProvider =
    NotifierProvider.autoDispose<AmpViewModel, AmpTuner?>(AmpViewModel.new);
