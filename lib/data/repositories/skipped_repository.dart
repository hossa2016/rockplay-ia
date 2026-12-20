import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/block_service.dart';

/// Versiones de YouTube que no se dejan reproducir en apps y la app cambia
/// por otra (lo que guarda BadVideos), y lo saltado en esta sesión.
abstract interface class SkippedRepository {
  /// Cuántas versiones hay guardadas (con y sin nombre).
  int get total;

  /// Nombre de cada versión guardada con nombre, de la más vieja a la última.
  List<String> names();

  /// Lo saltado en esta sesión, con el motivo técnico.
  List<String> session();

  Future<void> clear();
}

class AppSkippedRepository implements SkippedRepository {
  const AppSkippedRepository();

  @override
  int get total => BadVideos.ids.length;

  @override
  List<String> names() => BadVideos.names.values.toList();

  @override
  List<String> session() => List.of(SkipLog.entries);

  @override
  Future<void> clear() => BadVideos.clear();
}

final skippedRepositoryProvider =
    Provider<SkippedRepository>((ref) => const AppSkippedRepository());
