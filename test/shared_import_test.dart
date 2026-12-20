import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/share/shared_import.dart';
import 'package:rockplay/models/song.dart';

void main() {
  test('solo un enlace (con título corto) cuenta como enlace', () {
    expect(SharedImport.justLink('https://youtube.com/playlist?list=PL1'), isTrue);
    expect(SharedImport.justLink('Mi lista https://youtube.com/playlist?list=PL1'), isTrue);
    expect(SharedImport.justLink('${'Flyer del concierto ' * 10} https://youtu.be/x'), isFalse);
    expect(SharedImport.justLink('a\nb\nc\nd\ne https://youtu.be/x'), isFalse);
  });

  test('título del video compartido', () {
    expect(SharedImport.videoTitle('Soda Stereo - Persiana americana https://youtu.be/abc'),
        'Soda Stereo - Persiana americana');
    expect(SharedImport.videoTitle('https://youtu.be/abc'), 'Video compartido');
    expect(SharedImport.videoTitle('${'x' * 130} https://youtu.be/abc'), 'Video compartido');
  });

  test('vista previa de la lista', () {
    Song s(String t, [String a = 'Soda Stereo']) => Song(title: t, artist: a);
    expect(SharedImport.preview([s('Signos')]), '1 canción:\n• Soda Stereo - Signos');
    expect(SharedImport.preview([s('Video', '')]), '1 canción:\n• Video');
    final five = [for (var i = 1; i <= 5; i++) s('T$i')];
    expect(SharedImport.preview(five).split('\n').length, 6);
    expect(SharedImport.preview(five), endsWith('\n…'));
    expect(SharedImport.preview(const []), '0 canciones');
  });
}
