import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/dj_repository.dart';
import 'package:rockplay/models/song.dart';

Song _s(String id) => Song(title: id, artist: 'x', videoId: id);

void main() {
  test('mix: primero el artista, luego los parecidos intercalados sin repetir', () {
    final got = [
      [_s('a1'), _s('a2'), _s('a1')],
      [_s('b1'), _s('b2')],
      [_s('c1'), _s('a2'), _s('c2')],
    ];
    expect(DjLogic.assemble(got, 100).map((s) => s.videoId),
        ['a1', 'a2', 'b1', 'c1', 'b2', 'c2']);
    // El tope corta después de completar la vuelta en curso.
    expect(DjLogic.assemble(got, 3).length, 4);
    expect(DjLogic.assemble(const [], 10), isEmpty);
  });

  test('sugerencias: sin repetir fijadas, máximo 4 tuyas en Pulso, hasta 8', () {
    final mine = ['Soda Stereo', 'Caifanes', 'Zoé', 'Café Tacvba', 'Enanitos Verdes', 'Héroes del Silencio'];
    final rock = DjLogic.suggestions(['Soda Stereo'], mine, ['Metallica', 'Nirvana', 'AC/DC'], false,
        shuffle: false);
    expect(rock.contains('Soda Stereo'), isFalse);
    expect(rock.take(5), ['Caifanes', 'Zoé', 'Café Tacvba', 'Enanitos Verdes', 'Héroes del Silencio']);
    expect(rock.length, 7); // 1 fijada + 7 = 8
    final pulso = DjLogic.suggestions(const [], mine, ['Shakira', 'Karol G', 'Feid', 'Bad Bunny'], true,
        shuffle: false);
    expect(pulso.take(4), ['Soda Stereo', 'Caifanes', 'Zoé', 'Café Tacvba']);
    expect(pulso.length, 8);
  });
}
