part of '../assistant_service.dart';

/// «Lo nuevo»: listas armadas con lanzamientos reales de tus artistas.
/// Separado de assistant_service.dart solo para ordenar: mismo método.
extension _AssistantReleases on AssistantService {
  Future<AssistantResult?> _releases(String text) async {
    try {
      final now = DateTime.now();
      var year = now.year;
      var last = now.year;
      final m = RegExp(r'20\d\d').firstMatch(text);
      if (m != null) {
        year = int.parse(m.group(0)!);
        last = year;
      }
      final r2 = RegExp(r'(\d+|dos|tres)\s+años').firstMatch(text.toLowerCase());
      if (r2 != null) {
        final w = r2.group(1)!;
        final n = w == 'dos' ? 2 : w == 'tres' ? 3 : (int.tryParse(w) ?? 1);
        if (n >= 2 && n <= 5) {
          year = now.year - (n - 1);
          last = now.year;
        }
      }
      final from = DateTime(year, 1, 1);
      final days = now.difference(from).inDays + 1;
      if (days < 1) return null;

      final names = <String>{};
      try {
        names.addAll(await MixService.personalArtists());
      } catch (e) { AppLog.w('assistant_service', e); }
      final pool = <String>{
        if (MusicModeService.general)
          for (final e in GeneralCatalog.pools.values) ...e
        else ...[
          for (final k in const ['Rock clásico', 'Rock en español'])
            ...?kMixArtistPools[k],
          for (final e in kMixArtistPools.values) ...e,
        ],
      }.toList()
        ..shuffle();
      names.addAll(pool.take(130));

      // Por tandas: Deezer limita las peticiones y, si se piden todas a la
      // vez, muchas fallan en silencio.
      final all = names.toList();
      var rel = <ReleaseItem>[];
      for (var i = 0; i < all.length && rel.length < 70; i += 10) {
        final part = await ArtistInfoService.instance
            .recentReleases(all.skip(i).take(10).toList(), days: days, max: 60);
        final have = {for (final r in rel) '${r.artist}|${r.album.title}'};
        for (final r in part) {
          if (have.add('${r.artist}|${r.album.title}')) rel.add(r);
        }
        if (i + 10 < all.length) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
        }
      }
      rel = [
        for (final r in rel)
          if (r.album.year != null &&
              r.album.year! >= year &&
              r.album.year! <= last)
            r
      ];
      // Sin reediciones, en vivo ni recopilatorios; máximo 2 discos por banda.
      final bad = RegExp(
          r'\blive\b|en vivo|reissue|remaster|anniversary|aniversario|deluxe|'
          r'greatest|best of|collection|box set|expanded|\bdemos?\b|karaoke|'
          r'tribute|instrumental|director|\bversion\b|\bremix',
          caseSensitive: false);
      final perArtist = <String, int>{};
      rel.shuffle();
      rel = [
        for (final r in rel)
          if (!bad.hasMatch(r.album.title) &&
              (perArtist[r.artist] = (perArtist[r.artist] ?? 0) + 1) <= 3)
            r
      ];
      if (rel.length < 3) return null;

      final songs = <Song>[];
      final seen = <String>{};
      for (var i = 0; i < rel.length && songs.length < AiSettings.instance.maxSongs; i += 6) {
        final chunk = rel.skip(i).take(6).toList();
        final lists = await Future.wait([
          for (final r in chunk)
            ArtistInfoService.instance
                .albumTracks(r.album, r.artist)
                .catchError((Object _) => <Song>[]),
        ]);
        for (final l in lists) {
          for (final s in l.take(4)) {
            if (!bad.hasMatch(s.title) &&
                seen.add('${s.artist}|${s.title}'.toLowerCase())) {
              songs.add(s);
            }
          }
        }
      }
      if (songs.length < 5) return null;
      return AssistantResult(
        'Estos son lanzamientos reales de ${year == last ? '$year' : '$year a $last'} de ${MusicModeService.profile.artists} que te pueden gustar.',
        year == last ? 'Lanzamientos $year' : 'Lanzamientos $year-$last',
        songs,
        'Deezer',
      );
    } catch (err) {
      AppLog.w('assistant_service', err);
      return null;
    }
  }
}
