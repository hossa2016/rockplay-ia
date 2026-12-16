import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/recognizer.dart';

void main() {
  test('AudioTag: toma el candidato con más confianza', () {
    final r = Recognizer.pickAudioTag([
      {
        'confidence': 120,
        'time': '0 - 12',
        'tracks': [
          ['Otra', 'Alguien', 'X', 2001]
        ]
      },
      {
        'confidence': 321,
        'time': '0 - 12',
        'tracks': [
          ['Bulls On Parade', 'Rage Against the Machine', 'Evil Empire', 1996]
        ]
      },
    ])!;
    expect(r.title, 'Bulls On Parade');
    expect(r.artist, 'Rage Against the Machine');
    expect(r.album, 'Evil Empire');
  });

  test('AudioTag: respuesta vacía o rara → null', () {
    expect(Recognizer.pickAudioTag(null), isNull);
    expect(Recognizer.pickAudioTag([]), isNull);
    expect(
        Recognizer.pickAudioTag([
          {'confidence': 50, 'tracks': []}
        ]),
        isNull);
  });
}
