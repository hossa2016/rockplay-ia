import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/assistant_service.dart';
import 'package:rockplay/services/deezer_service.dart';

void main() {
  test('«algo nuevo» se reconoce; una lista normal no', () {
    expect(AssistantService.wantsDiscovery('Quiero algo nuevo'), isTrue);
    expect(AssistantService.wantsDiscovery('bandas que no conozca'), isTrue);
    expect(AssistantService.wantsDiscovery('Sorpréndeme'), isTrue);
    expect(AssistantService.wantsDiscovery('algo tranquilo para estudiar'), isFalse);
  });

  test('verify: quita las inexistentes, corrige nombres y deja las dudosas', () async {
    final songs = [
      Song(title: 'out of the black', artist: 'royal blood'),
      Song(title: 'Canción inventada', artist: 'Banda X'),
      Song(title: 'Sin red', artist: 'Banda Y'),
    ];
    final r = await AssistantService.instance.verify(songs, match: (a, t) async {
      if (a == 'royal blood') {
        return Song(title: 'Out of the Black', artist: 'Royal Blood');
      }
      if (a == 'Banda Y') throw Exception('sin internet');
      return null;
    });
    expect(r.$2, 1);
    expect(r.$1.map((s) => s.title).toList(), ['Out of the Black', 'Sin red']);
  });

  test('comparar nombres con Deezer', () {
    expect(DeezerService.sameArtist('The Beatles', 'Beatles'), isTrue);
    expect(DeezerService.sameTitle('Hey Jude - Remastered 2015', 'Hey Jude'), isTrue);
    expect(DeezerService.sameTitle('De Música Ligera (En Vivo)', 'De música ligera'), isTrue);
    expect(DeezerService.sameArtist('Soda Stereo', 'Los Prisioneros'), isFalse);
  });
}
