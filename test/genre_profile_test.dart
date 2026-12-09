import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/music_mode.dart';

void main() {
  test('el perfil de cada modo da las mismas palabras que antes', () async {
    MusicModeService.mode.value = MusicMode.rock;
    final r = MusicModeService.profile;
    expect(modeKey('history'), 'history');
    expect(r.yourArtists, 'Tus bandas');
    expect(r.newArtists, 'Bandas nuevas');
    expect(r.oneOfYours, 'Una de tus bandas');
    expect(r.appName, 'RockPlay IA');

    MusicModeService.mode.value = MusicMode.general;
    final g = MusicModeService.profile;
    expect(modeKey('history'), 'g_history');
    expect(g.myArtists, 'Mis artistas');
    expect(g.newArtists, 'Artistas nuevos');
    expect(g.otherArtist, 'Otro artista');
    expect(g.assistantIntro, contains('Pulso'));
    MusicModeService.mode.value = MusicMode.rock;
  });
}
