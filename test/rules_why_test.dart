// Listas sin IA: cada canción dice por qué está.
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/assistant_service.dart';

void main() {
  final a = Song(title: 'Last Resort', artist: 'Papa Roach');
  final b = Song(title: 'Black', artist: 'Pearl Jam');
  final c = Song(title: 'Zombie', artist: 'The Cranberries');

  test('nombrado, escuchado esta semana y lo pedido', () {
    final w = AssistantService.whyFor([a, b, c],
        title: 'Grunge y 90s',
        named: const ['The Cranberries'],
        week: const {'papa roach': 12});
    expect(w[AssistantResult.whyKey(a)],
        'Escuchaste a Papa Roach 12 veces esta semana.');
    expect(w[AssistantResult.whyKey(b)], 'Encaja con «Grunge y 90s», lo que pediste.');
    expect(w[AssistantResult.whyKey(c)], 'Nombraste a The Cranberries.');
  });

  test('para descubrir y parecido a', () {
    expect(
        AssistantService.whyFor([b], title: 'Para descubrir')[
            AssistantResult.whyKey(b)],
        'Para descubrir: no lo has escuchado.');
    expect(
        AssistantService.whyFor([b], title: 'Parecido a Nirvana')[
            AssistantResult.whyKey(b)],
        'Suena parecido a Nirvana.');
  });
}
