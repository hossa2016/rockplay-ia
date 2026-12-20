export '../../data/repositories/artist_repository.dart'
    show ArtistRepository, ArtistInfo, AlbumInfo, Concert, artistRepositoryProvider;

import '../../data/repositories/artist_repository.dart';

class ArtistLogic {
  ArtistLogic._();

  /// «Toca pronto en…»: el primero que no haya pasado (hoy cuenta).
  static String? soonText(List<Concert> l, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    for (final c in l) {
      final d = c.date;
      if (d != null && d.isBefore(today)) continue;
      return 'Toca pronto en ${c.city.isEmpty ? 'Colombia' : c.city}'
          '${d == null ? '' : ' · ${d.day}/${d.month}/${d.year}'}';
    }
    return null;
  }

  static String albumSubtitle(String artist, AlbumInfo al) =>
      [artist, if (al.year != null) '${al.year}'].join(' · ');
}
