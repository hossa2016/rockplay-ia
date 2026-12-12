// Locutor sin IA: las plantillas usan solo datos reales.
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/dj_voice.dart';

void main() {
  final prev = Song(title: 'Black', artist: 'Pearl Jam');
  final next = Song(title: 'Lithium', artist: 'Nirvana', album: 'Nevermind');

  test('nombra las dos canciones, el disco y la emisora', () {
    final t = DjVoice.templateLine(prev, next, station: 'Radio Grunge');
    expect(t, startsWith('Estás en Radio Grunge. '));
    expect(t, contains('Nirvana'));
    expect(t, contains('Viene del disco Nevermind.'));
  });

  test('sin disco usa la primera frase de la biografía, sin paréntesis', () {
    final t = DjVoice.templateLine(prev, Song(title: 'Lithium', artist: 'Nirvana'),
        bio: 'Nirvana (Aberdeen, 1987) fue una banda de grunge. Otra frase.');
    expect(t, endsWith('Nirvana fue una banda de grunge.'));
  });

  test('las variantes cambian con pick y la dedicatoria va al final', () {
    final a = DjVoice.templateLine(prev, next, pick: 0);
    final b = DjVoice.templateLine(prev, next, pick: 1);
    expect(a, isNot(b));
    expect(DjVoice.templateLine(prev, next, dedication: ' La pidió Ana.'),
        endsWith('La pidió Ana.'));
  });

  test('una biografía sin punto o muy larga no se lee', () {
    expect(DjVoice.firstSentence(''), '');
    expect(DjVoice.firstSentence('sin punto final'), '');
    expect(DjVoice.firstSentence('${'a' * 200}.'), '');
  });
}
