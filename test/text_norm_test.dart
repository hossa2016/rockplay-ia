import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/deezer_service.dart';
import 'package:rockplay/services/text_norm.dart';
import 'package:rockplay/services/track_info_service.dart';

void main() {
  test('las tildes no impiden reconocer al artista', () {
    expect(DeezerService.sameArtist('Heroes del Silencio', 'Héroes del Silencio'), isTrue);
    expect(DeezerService.sameArtist('Mana', 'Maná'), isTrue);
    expect(DeezerService.sameTitle('Cancion del Mariachi', 'Canción del Mariachi'), isTrue);
    expect(TextNorm.fold('Café Tacvba'), 'cafetacvba');
    expect(TextNorm.words('  Mr.  Brightside - Live '), 'mr brightside live');
  });

  test('título limpio sin remaster ni versiones', () {
    expect(TrackInfoService.cleanTitle('Mr. Brightside (Jacques Lu Cont Remix)'), 'Mr. Brightside');
    expect(TrackInfoService.cleanTitle('Paint It Black - Remastered 2002'), 'Paint It Black');
    expect(TrackInfoService.cleanTitle('Hey Jude'), 'Hey Jude');
  });

  test('recopilatorios', () {
    expect(DeezerService.isCompilation('Nu Rock', 'The Killers'), isTrue);
    expect(DeezerService.isCompilation('Best of 2000s', 'The Killers'), isTrue);
    expect(DeezerService.isCompilation('Hot Fuss', 'The Killers'), isFalse);
    expect(DeezerService.isCompilation('Rock or Bust', 'AC/DC'), isTrue);
  });
}
