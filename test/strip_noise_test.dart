import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/text_norm.dart';

void main() {
  test('quita el ruido de YouTube y conserva tildes', () {
    expect(TextNorm.stripVideoNoise('Héroes del Silencio - Entre dos tierras (Official Video) [HD]'),
        'Héroes del Silencio - Entre dos tierras');
    expect(TextNorm.stripVideoNoise('Soda Stereo VEVO'), 'Soda Stereo');
    expect(TextNorm.stripVideoNoise('De música ligera Lyrics'), 'De música ligera');
  });

  test('«sub español» solo se quita si se pide', () {
    expect(TextNorm.stripVideoNoise('Creep sub español'), 'Creep sub español');
    expect(TextNorm.stripVideoNoise('Creep sub español', subtitles: true), 'Creep');
  });
}
