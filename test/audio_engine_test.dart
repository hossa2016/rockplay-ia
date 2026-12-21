import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/audio_engine.dart';

void main() {
  test('el motor de video guarda lo que le avisa EmbedBridge', () {
    final e = EmbedEngine();
    expect(e.playing, isFalse);
    e
      ..playing = true
      ..position = const Duration(seconds: 42);
    expect(e.playing, isTrue);
    expect(e.position.inSeconds, 42);
  });

  test('sin id de video o sin reproductor hay que recargar', () {
    final e = EmbedEngine();
    // En pruebas no hay WebView: el controlador es null.
    expect(e.needsReload(Song(title: 'Signos', artist: 'Soda Stereo', videoId: 'abc')), isTrue);
    expect(e.needsReload(Song(title: 'Signos', artist: 'Soda Stereo')), isTrue);
  });
}
