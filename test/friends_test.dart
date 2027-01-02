import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/list_suggest_repository.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/band_feed.dart';
import 'package:rockplay/services/import_service.dart';
import 'package:rockplay/services/taste_blend.dart';

void main() {
  group('mezcla de gustos', () {
    final mine = {'Soda Stereo': 40, 'Metallica': 20, 'Aterciopelados': 5};
    final mySongs = [
      Song(title: 'De música ligera', artist: 'Soda Stereo'),
      Song(title: 'One', artist: 'Metallica'),
    ];

    test('el código va y vuelve', () {
      final code = TasteBlend.pack('Ana', mine, mySongs);
      expect(TasteBlend.find('mira esto $code ok'), code);
      final f = TasteBlend.unpack(code)!;
      expect(f.name, 'Ana');
      expect(f.artists['Metallica'], 20);
      expect(f.songs.first.title, 'De música ligera');
    });

    test('mismo gusto: 100 %; nada en común: 0 %', () {
      expect(TasteBlend.affinity(mine, mine), 100);
      expect(TasteBlend.affinity(mine, {'Bad Bunny': 50}), 0);
      final some = TasteBlend.affinity(mine, {'metallica': 30, 'Queen': 30});
      expect(some, greaterThan(0));
      expect(some, lessThan(100));
    });

    test('la lista empieza por lo que tienen en común y no repite', () {
      final f = FriendTaste('Ana', {'Metallica': 9, 'Queen': 9}, [
        Song(title: 'Bohemian Rhapsody', artist: 'Queen'),
        Song(title: 'One', artist: 'Metallica'),
        Song(title: 'Enter Sandman', artist: 'Metallica'),
      ]);
      final b = TasteBlend.blend(mine, mySongs, f);
      expect(b.shared, ['Metallica']);
      expect(b.mix.first.artist, 'Metallica');
      expect(b.mix.where((s) => s.title == 'One').length, 1);
      expect(b.mix.length, 4);
    });

    test('un código dañado no revienta', () {
      expect(TasteBlend.unpack('rpt1.%%%'), isNull);
      expect(TasteBlend.unpack('rpl1.abc'), isNull);
    });
  });

  group('la banda', () {
    test('códigos', () {
      final t = BandFeed.newTopic();
      final code = BandFeed.codeFor(t);
      expect(BandFeed.find('únete: $code'), code);
      expect(BandFeed.topicOf(code), t);
      expect(BandFeed.topicOf('rpb1.otra-cosa'), isNull);
    });

    test('lo último de cada amigo, sin mí', () {
      String line(String n, String t, int time) => jsonEncode({
            'event': 'message',
            'time': time,
            'message': jsonEncode({'n': n, 'a': 'Soda Stereo', 't': t, 'v': 'dQw4w9WgXcQ'}),
          });
      final body = [
        line('Ana', 'Vieja', 100),
        line('Ana', 'Nueva', 200),
        line('Yo', 'Mía', 300),
        line('Luis', 'Otra', 150),
        jsonEncode({'event': 'open'}),
        'basura',
      ].join('\n');
      final l = BandFeed.parse(body, me: 'Yo');
      expect(l.map((e) => e.name), ['Ana', 'Luis']);
      expect(l.first.song.title, 'Nueva');
      expect(l.first.song.videoId, 'dQw4w9WgXcQ');
    });
  });

  test('enlace de Spotify: lista pública sin cuenta', () {
    expect(ImportService.spotifyId('https://open.spotify.com/intl-es/playlist/37i9dQZF1DXcBWIGoYBM5M?si=x'),
        ('playlist', '37i9dQZF1DXcBWIGoYBM5M'));
    expect(ImportService.isSpotify('https://youtube.com/x'), isFalse);
    final data = jsonEncode({
      'props': {
        'pageProps': {
          'state': {
            'data': {
              'entity': {
                'name': 'Rock en español',
                'trackList': [
                  {'title': 'Persiana americana', 'subtitle': 'Soda Stereo'},
                  {'title': 'Florecita rockera', 'subtitle': 'Aterciopelados, Otro'},
                ],
              },
            },
          },
        },
      },
    });
    final html = '<html><script id="__NEXT_DATA__" type="application/json">$data</script></html>';
    final (name, songs) = ImportService.spotifyFromHtml(html);
    expect(name, 'Rock en español');
    expect(songs.length, 2);
    expect(songs[1].artist, 'Aterciopelados');
    expect(songs[1].query, 'Aterciopelados Florecita rockera');
  });

  test('sugeridas: los artistas que más se repiten en la lista', () {
    final l = [
      Song(title: 'a', artist: 'Queen'),
      Song(title: 'b', artist: 'Metallica'),
      Song(title: 'c', artist: 'Queen'),
      Song(title: 'd', artist: 'Soda Stereo'),
      Song(title: 'e', artist: 'Metallica'),
      Song(title: 'f', artist: 'queen'),
    ];
    expect(AppListSuggestRepository.topArtists(l), ['Queen', 'Metallica']);
  });
}
