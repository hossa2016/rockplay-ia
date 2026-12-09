import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/download_service.dart';

void main() {
  final s = Song(
      title: '7 Seconds (Ft Neneh Cherry) (1994)',
      artist: 'Youssou N Dour',
      query: 'local:1');

  test('usa título y artista de las etiquetas y conserva el año', () {
    final r = DownloadService.namesFromTags(s, '7 Seconds', "Youssou N'Dour");
    expect(r.title, '7 Seconds (1994)');
    expect(r.artist, "Youssou N'Dour");
    expect(r.query, 'local:1');
  });

  test('ignora etiquetas inútiles', () {
    expect(identical(DownloadService.namesFromTags(s, 'Track 01', 'Unknown Artist'), s), isTrue);
    expect(identical(DownloadService.namesFromTags(s, '', 'X'), s), isTrue);
  });
}
