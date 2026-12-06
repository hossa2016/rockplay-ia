// Pruebas de la lógica que más se usa: reconocer la misma canción escrita
// de formas distintas y contar lo más escuchado. Corren en GitHub antes de
// construir cada versión.
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/block_service.dart';
import 'package:rockplay/services/download_service.dart';
import 'package:rockplay/services/stats_service.dart';
import 'package:rockplay/services/library_service.dart';

void main() {
  group('Normalizar nombres', () {
    test('quita acentos, mayúsculas y signos', () {
      expect(BlockService.norm('Canción Ñoña!'), 'cancionnona');
    });
    test('ignora artículos iniciales del artista', () {
      expect(BlockService.normName('The Beatles'),
          BlockService.normName('Beatles'));
      expect(BlockService.normName('Los Prisioneros'),
          BlockService.normName('prisioneros'));
    });
  });

  group('Misma canción, distinta versión', () {
    test('(Live) y (Remastered) cuentan como la misma', () {
      final a = BlockService.songKeyOf('Seven Nation Army (Live)', 'The White Stripes');
      final b = BlockService.songKeyOf('Seven Nation Army [Remastered]', 'White Stripes');
      expect(a, b);
    });
    test('canciones distintas no se confunden', () {
      expect(BlockService.songKeyOf('Creep', 'Radiohead'),
          isNot(BlockService.songKeyOf('Karma Police', 'Radiohead')));
    });
  });

  group('Clave de descarga', () {
    test('usa el video si lo hay', () {
      final s = Song(title: 'X', artist: 'Y', videoId: 'abc123');
      expect(DownloadService.keyOf(s), 'v:abc123');
    });
    test('sin video, usa título y artista', () {
      final s = Song(title: 'Lamento Boliviano (En vivo)', artist: 'Enanitos Verdes');
      expect(DownloadService.keyOf(s), startsWith('k:'));
      expect(DownloadService.keyOf(s),
          DownloadService.keyOf(Song(title: 'Lamento Boliviano', artist: 'Enanitos Verdes')));
    });
  });

  group('Nombres de MP3', () {
    test('año, disco y pista pasan al final', () {
      expect(DownloadService.cleanName(
              '2010 - 0 - 13 - We No Speak Americano (Panamericano)',
              'Yolanda Be Cool'),
          ('We No Speak Americano (Panamericano) (2010)', 'Yolanda Be Cool'));
      expect(DownloadService.cleanName('1983 - 0 - 12 - Owner Of A Lonely Heart', 'Yes').$1,
          'Owner Of A Lonely Heart (1983)');
    });
    test('año guardado como artista', () {
      expect(DownloadService.cleanName('A-ha - Take On Me', '1985'),
          ('Take On Me (1985)', 'A-ha'));
    });
    test('números que no son año no se tocan', () {
      expect(DownloadService.cleanName('99 Luftballons', 'Nena').$1, '99 Luftballons');
      expect(DownloadService.cleanName('1999', 'Prince').$1, '1999');
    });
    test('solo número de pista', () {
      expect(DownloadService.cleanName('07 - Creep', 'Radiohead').$1, 'Creep');
    });
  });

  group('Favoritos e historial con MP3', () {
    test('cada MP3 tiene su propia clave', () {
      final a = Song(title: 'Creep', artist: 'Radiohead', query: 'local:1');
      final b = Song(title: 'Karma Police', artist: 'Radiohead', query: 'local:2');
      expect(LibraryService.keyOf(a), isNot(LibraryService.keyOf(b)));
      expect(LibraryService.keyOf(a), isNotEmpty);
    });
    test('los de YouTube usan su video', () {
      expect(LibraryService.keyOf(Song(title: 'X', artist: 'Y', videoId: 'abc')), 'abc');
    });
    test('nombres viejos de MP3 se arreglan al leerlos', () {
      final s = Song.fromJson({
        'title': '1983 - 0 - 12 - Owner Of A Lonely Heart',
        'artist': 'Yes',
        'query': 'local:9',
      });
      expect(s.title, 'Owner Of A Lonely Heart (1983)');
    });
  });

  group('Lo más escuchado', () {
    PlayEntry p(String t, String a) => PlayEntry(0, a, t, '', '');
    test('agrupa versiones de la misma canción', () {
      final top = StatsService.topSongs([
        p('Creep', 'Radiohead'),
        p('Creep (Live)', 'Radiohead'),
        p('Karma Police', 'Radiohead'),
      ]);
      expect(top.first.count, 2);
      expect(top.first.name, startsWith('Creep'));
      expect(top.length, 2);
    });
    test('respeta el límite n', () {
      final plays = [for (var i = 0; i < 20; i++) p('Canción $i', 'Banda')];
      expect(StatsService.topSongs(plays, n: 5).length, 5);
    });
  });
}
