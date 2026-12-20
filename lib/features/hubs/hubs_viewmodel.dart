import '../../data/repositories/hub_repository.dart';
import '../../models/song.dart';

export '../../data/repositories/hub_repository.dart'
    show HubRepository, Concert, hubRepositoryProvider;

class HubLogic {
  HubLogic._();

  /// El próximo concierto (desde hace 12 h, por si es hoy): para la quiniela.
  static Concert? nextConcert(List<Concert> l, DateTime now) {
    final from = now.subtract(const Duration(hours: 12));
    Concert? next;
    for (final c in l) {
      final d = c.date;
      if (d == null || d.isBefore(from)) continue;
      if (next == null || d.isBefore(next.date!)) next = c;
    }
    return next;
  }

  /// Hay una canción (no radio) para el modo ensayo.
  static bool canRehearse(Song? s) => s != null && !s.isRadio;

  /// Hay un artista para el árbol del riff.
  static bool hasArtist(Song? s) => s != null && !s.isRadio && s.artist.isNotEmpty;
}
