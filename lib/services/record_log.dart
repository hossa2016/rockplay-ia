import 'dart:convert';

import 'artist_info_service.dart';
import 'mix_service.dart';
import 'music_mode.dart';
import 'prefs.dart';
import 'stats_service.dart';
import 'app_log.dart';

/// Un disco de la estantería, con cuánto llevas escuchado.
class ShelfAlbum {
  final String artist;
  final String title;
  final String cover;
  final int? year;
  final int heard; // canciones distintas que escuchaste
  final int total; // canciones del disco
  const ShelfAlbum(this.artist, this.title, this.cover, this.year, this.heard,
      this.total);
  bool get complete => total > 0 && heard >= total;
  double get pct => total == 0 ? 0 : heard / total;
}

/// Progreso de la discografía de un artista.
class Discography {
  final String artist;
  final List<ShelfAlbum> albums;
  const Discography(this.artist, this.albums);
  int get completeCount => albums.where((a) => a.complete).length;
  double get pct => albums.isEmpty
      ? 0
      : albums.map((a) => a.pct).reduce((a, b) => a + b) / albums.length;
}

/// Bitácora de discos: los discos que escuchaste completos van a tu
/// estantería, con el % de cada discografía e insignias.
///
/// Toma tus 8 artistas más escuchados, sus discos de estudio (Deezer) y tus
/// escuchas de los últimos 2 años. Las listas de canciones se guardan una
/// semana para no repetir consultas.
class RecordLog {
  RecordLog._();

  static String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '')
      .replaceAll(RegExp(r' - .*'), '')
      .replaceAll(RegExp(r'[^a-z0-9áéíóúñü ]'), '')
      .trim();

  static Future<List<Discography>> build() async {
    final artists = (await MixService.personalArtists()).take(8).toList();
    final plays = await StatsService.instance.plays(days: 730);
    final heardBy = <String, Set<String>>{};
    for (final p in plays) {
      heardBy.putIfAbsent(p.artist.toLowerCase(), () => {}).add(norm(p.title));
    }
    final out = <Discography>[];
    for (final name in artists) {
      try {
        final info = await ArtistInfoService.instance.artist(name);
        if (info == null) continue;
        final heard = <String>{
          for (final e in heardBy.entries)
            if (e.key.contains(name.toLowerCase())) ...e.value
        };
        final albums = <ShelfAlbum>[];
        for (final a in (await ArtistInfoService.instance.albums(info.id)).take(10)) {
          final tracks = await _tracks(a, info.name);
          if (tracks.length < 5) continue; // fuera sencillos y EP cortos
          final h = tracks.where(heard.contains).length;
          albums.add(ShelfAlbum(info.name, a.title, a.cover, a.year, h, tracks.length));
        }
        if (albums.isNotEmpty) out.add(Discography(info.name, albums));
      } catch (e) { AppLog.w('record_log', e); }
    }
    return out;
  }

  static Future<List<String>> _tracks(AlbumInfo a, String artist) async {
    final ck = modeKey('rl_tracks_${a.id}');
    final sp = await Prefs.get();
    try {
      final raw = sp.getString(ck);
      if (raw != null) {
        final j = jsonDecode(raw) as Map;
        if (DateTime.now().millisecondsSinceEpoch - (j['at'] as num) <
            const Duration(days: 7).inMilliseconds) {
          return [for (final t in j['t'] as List) '$t'];
        }
      }
    } catch (e) { AppLog.w('record_log', e); }
    final songs = await ArtistInfoService.instance.albumTracks(a, artist);
    final t = [for (final s in songs) norm(s.title)];
    await sp.setString(ck,
        jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 't': t}));
    return t;
  }

  /// Insignias según lo completado.
  static List<String> badges(List<Discography> d) {
    final complete = d.expand((x) => x.albums).where((a) => a.complete).length;
    final out = <String>[];
    if (complete >= 1) out.add('Primer disco completo');
    if (complete >= 5) out.add('Coleccionista: 5 discos');
    if (complete >= 15) out.add('Disquera ambulante: 15 discos');
    for (final x in d) {
      if (x.albums.isNotEmpty && x.completeCount == x.albums.length) {
        out.add('Discografía completa: ${x.artist}');
      }
    }
    return out;
  }
}
