import '../../data/repositories/key_share_repository.dart';

export '../../data/repositories/key_share_repository.dart'
    show KeyShareRepository, keyShareRepositoryProvider;

class KeyShareLogic {
  KeyShareLogic._();

  /// Las que se marcan al abrir: todas menos las de pago (si solo hay de
  /// pago, todas).
  static Set<String> defaultSelection(Iterable<String> all, Set<String> paid) {
    final s = {for (final k in all) if (!paid.contains(k)) k};
    return s.isEmpty ? all.toSet() : s;
  }

  /// Claves propias que cambiarían por las del amigo (por nombre).
  static List<String> clash(
          Map<String, String> mine, Map<String, String> theirs, Map<String, String> names) =>
      [
        for (final k in theirs.keys)
          if ((mine[k] ?? '').isNotEmpty && mine[k] != theirs[k]) names[k] ?? k,
      ];

  static String label(String k, Map<String, String> names, Set<String> paid) =>
      '${names[k] ?? k}${paid.contains(k) ? ' (de pago)' : ''}';

  static String list(Iterable<String> keys, Map<String, String> names) =>
      keys.map((k) => names[k] ?? k).join(', ');
}
