import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/recognizer.dart';

void main() {
  const song = Recognized('Soda Stereo', 'De música ligera', 'Canción animal');
  Future<Recognized?> found() async => song;
  Future<Recognized?> none() async => null;
  Future<Recognized?> fails(String m) async => throw RecognizeError(m);

  test('devuelve la del primer servicio sin preguntar al segundo', () async {
    var second = false;
    final r = await Recognizer.firstFound([
      found,
      () async {
        second = true;
        return null;
      },
    ]);
    expect(r, same(song));
    expect(second, isFalse);
  });

  test('si el primero no la conoce, pregunta al segundo', () async {
    expect(await Recognizer.firstFound([none, found]), same(song));
  });

  test('si el primero falla, el segundo puede encontrarla', () async {
    expect(await Recognizer.firstFound([() => fails('a'), found]), same(song));
  });

  test('nadie la conoce: null', () async {
    expect(await Recognizer.firstFound([none, none]), isNull);
  });

  test('uno no la conoce y el otro falla: null, no error', () async {
    expect(await Recognizer.firstFound([none, () => fails('b')]), isNull);
    expect(await Recognizer.firstFound([() => fails('a'), none]), isNull);
  });

  test('todos fallan: lanza el error del primero', () async {
    await expectLater(
      Recognizer.firstFound([() => fails('primero'), () => fails('segundo')]),
      throwsA(isA<RecognizeError>()
          .having((e) => e.message, 'message', 'primero')),
    );
  });

  test('sin servicios: null', () async {
    expect(await Recognizer.firstFound([]), isNull);
  });
}
