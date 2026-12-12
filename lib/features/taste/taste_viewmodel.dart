import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/taste_repository.dart';

export '../../data/repositories/taste_repository.dart' show TasteData;

/// ViewModel de «Mi gusto musical»: carga el perfil y lo guarda. Los
/// controladores de texto viven en la pantalla.
class TasteViewModel extends AsyncNotifier<TasteData> {
  @override
  Future<TasteData> build() => ref.read(tasteRepositoryProvider).load();

  int get maxText => ref.read(tasteRepositoryProvider).maxText;

  /// Guarda los dos textos, recortados al largo máximo.
  Future<void> save(String about, String avoid) async {
    final repo = ref.read(tasteRepositoryProvider);
    String cut(String s) {
      final t = s.trim();
      return t.length > repo.maxText ? t.substring(0, repo.maxText) : t;
    }

    await repo.save(about: cut(about), avoid: cut(avoid));
  }
}

final tasteViewModelProvider =
    AsyncNotifierProvider.autoDispose<TasteViewModel, TasteData>(
        TasteViewModel.new);
