import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/hubs/hubs_viewmodel.dart';
import 'package:rockplay/models/song.dart';

Concert _c(String b, DateTime? d) => Concert(band: b, city: 'Bogotá', venue: 'X', date: d);

void main() {
  final now = DateTime(2026, 12, 20, 10);

  test('la quiniela abre el concierto más próximo (incluye el de anoche)', () {
    final l = [
      _c('Lejos', DateTime(2027, 3, 1)),
      _c('Pasado', DateTime(2026, 12, 18)),
      _c('Sin fecha', null),
      _c('Anoche', DateTime(2026, 12, 19, 23)),
      _c('Pronto', DateTime(2026, 12, 28)),
    ];
    expect(HubLogic.nextConcert(l, now)!.band, 'Anoche');
    expect(HubLogic.nextConcert([_c('Pasado', DateTime(2026, 12, 1))], now), isNull);
    expect(HubLogic.nextConcert(const [], now), isNull);
  });

  test('ensayo y árbol del riff piden una canción', () {
    final song = Song(title: 'Signos', artist: 'Soda Stereo');
    final radio = Song(title: 'Radioacktiva', artist: '', query: 'radio:1');
    final noArtist = Song(title: 'Video', artist: '');
    expect(HubLogic.canRehearse(song), isTrue);
    expect(HubLogic.canRehearse(radio), isFalse);
    expect(HubLogic.canRehearse(null), isFalse);
    expect(HubLogic.hasArtist(song), isTrue);
    expect(HubLogic.hasArtist(noArtist), isFalse);
  });
}
