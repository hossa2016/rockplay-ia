import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/list_share.dart';

void main() {
  test('lista compartida: ida y vuelta, dentro de un mensaje', () {
    final songs = [
      for (var i = 0; i < 120; i++)
        Song(title: 'Canción $i', artist: 'Héroes del Silencio', videoId: 'abcdefghij${i % 10}'),
    ];
    final code = ListShare.pack('Viaje', songs);
    final msg = '🎸 Viaje (120 canciones)\n• algo\n\nÁbrela:\n$code';
    final found = ListShare.find(msg);
    expect(found, code);
    final r = ListShare.unpack(found!)!;
    expect(r.$1, 'Viaje');
    expect(r.$2.length, 120);
    expect(r.$2.first.artist, 'Héroes del Silencio');
    expect(r.$2[3].videoId, 'abcdefghij3');
  });

  test('código dañado o recortado', () {
    expect(ListShare.unpack('rpl1.nada'), isNull);
    final code = ListShare.pack('X', [Song(title: 'a', artist: 'b')]);
    expect(ListShare.unpack(code.substring(0, code.length ~/ 2)), isNull);
  });

  test('enlace de YouTube suelto', () {
    expect(ListShare.videoIdOf('mira esto https://youtu.be/dQw4w9WgXcQ?si=x'), 'dQw4w9WgXcQ');
    expect(ListShare.videoIdOf('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3'), 'dQw4w9WgXcQ');
    expect(ListShare.videoIdOf('hola'), isNull);
  });
  test('código que infla demasiado se rechaza', () {
    final big = utf8.encode('{"t":"x","s":[["a","${'b' * 400000}"]]}');
    final z = gzip.encode(big);
    final code = ListShare.prefix + base64Url.encode(z).replaceAll('=', '');
    expect(ListShare.unpack(code), isNull);
  });
}
