import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/ai_settings.dart';
import '../../services/taste_profile.dart';

/// Lo que el usuario escribió de su gusto y lo que la app aprendió.
class TasteData {
  final String about;
  final String avoid;

  /// «Aprender de lo que escucho» encendido.
  final bool learn;

  /// Artistas del último año (lo reciente pesa más). Vacío si [learn] está
  /// apagado.
  final List<String> longTerm;

  const TasteData({
    this.about = '',
    this.avoid = '',
    this.learn = true,
    this.longTerm = const [],
  });
}

/// «Mi gusto musical»: leer y guardar el perfil de gusto.
abstract interface class TasteRepository {
  /// Largo máximo de cada texto.
  int get maxText;
  Future<TasteData> load();
  Future<void> save({required String about, required String avoid});
}

class AppTasteRepository implements TasteRepository {
  const AppTasteRepository();

  @override
  int get maxText => TasteProfile.maxText;

  @override
  Future<TasteData> load() async {
    final t = TasteProfile.instance;
    await t.load();
    await AiSettings.instance.load();
    final learn = AiSettings.instance.learn;
    return TasteData(
      about: t.about,
      avoid: t.avoid,
      learn: learn,
      longTerm: learn ? await t.longTerm() : const [],
    );
  }

  @override
  Future<void> save({required String about, required String avoid}) =>
      TasteProfile.instance.setText(about: about, avoid: avoid);
}

final tasteRepositoryProvider =
    Provider<TasteRepository>((ref) => const AppTasteRepository());
