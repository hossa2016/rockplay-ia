import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/assistant_service.dart';
import 'package:rockplay/services/mood_mine.dart';

Song _s(String a, String t) =>
    Song(title: t, artist: a, album: '', image: '', url: '', videoId: '', query: '');

void main() {
  test('cada ánimo tiene su rango de ritmo', () {
    expect(MoodMine.fits('Melancólico', 72), isTrue);
    expect(MoodMine.fits('Melancólico', 140), isFalse);
    expect(MoodMine.fits('Con energía', 150), isTrue);
    expect(MoodMine.fits('Con energía', 80), isFalse);
    expect(MoodMine.fits('Con energía', 0), isFalse); // ritmo desconocido
    expect(MoodMine.range('Quiero algo nuevo'), isNull);
  });

  test('elige de lo tuyo solo las que tienen el ritmo', () {
    final lenta = _s('Radiohead', 'No Surprises');
    final rapida = _s('Ramones', 'Blitzkrieg Bop');
    final sinDato = _s('X', 'Y');
    final bpm = {lenta.matchKey: 76, rapida.matchKey: 177};
    expect(MoodMine.choose('Melancólico', [lenta, rapida, sinDato], bpm, 5),
        [lenta]);
    expect(MoodMine.choose('Con energía', [lenta, rapida, sinDato], bpm, 5),
        [rapida]);
  });

  test('tus canciones van primero, sin repetir y sin pasar el máximo', () {
    final mia = _s('Radiohead', 'No Surprises');
    final r = AssistantResult('ok', 'Melancólico',
        [_s('A', '1'), _s('Radiohead', 'No Surprises'), _s('B', '2')], 'Groq');
    final m = AssistantService.mergeYours(r, [mia], 3);
    expect(m.songs.map((s) => s.title), ['No Surprises', '1', '2']);
    expect(m.why[AssistantResult.whyKey(mia)],
        'De tu música: tiene el ritmo de «Melancólico».');
    expect(AssistantService.mergeYours(r, const [], 3), same(r));
  });
}
