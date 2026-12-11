import '../models/song.dart';
import 'mix_service.dart';
import 'music_api_service.dart';
import 'app_log.dart';

/// «Solo en vivo»: versiones en concierto de tus artistas.
class LiveMix {
  LiveMix._();

  static final RegExp _live = RegExp(
      r'\b(live|en vivo|en directo|unplugged|ac[uú]stico|concierto|mtv|session|festival)\b',
      caseSensitive: false);

  static bool isLive(Song s) => _live.hasMatch(s.title);

  static Future<List<Song>> build({int artists = 8, int each = 3}) async {
    var names = await MixService.personalArtists();
    if (names.isEmpty) names = await MixService.seedArtists();
    final api = MusicApiService.shared;
    final lists = await Future.wait([
      for (final a in names.take(artists))
        () async {
          try {
            final res = await api.search('$a live');
            return [
              for (final s in res)
                if (isLive(s) && s.artist.toLowerCase().contains(a.toLowerCase().split(' ').first)) s
            ].take(each).toList();
          } catch (err) {
            AppLog.w('live_mix', err);
            return <Song>[];
          }
        }()
    ]);
    // Intercaladas: una de cada artista por vuelta.
    final out = <Song>[];
    for (var k = 0; k < each; k++) {
      for (final l in lists) {
        if (k < l.length) out.add(l[k]);
      }
    }
    return out;
  }
}
