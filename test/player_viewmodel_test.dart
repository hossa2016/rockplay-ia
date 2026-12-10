import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/features/player/player_viewmodel.dart';
import 'package:rockplay/services/music_mode.dart';
import 'package:rockplay/services/track_info_service.dart';
import 'package:rockplay/theme/app_theme.dart';

void main() {
  group('PlayerLogic', () {
    test('grises y casi negros quedan en el rojo de la marca', () {
      expect(PlayerLogic.readable(null, general: false), AppColors.red);
      expect(PlayerLogic.readable(const Color(0xFF808080), general: false),
          AppColors.red);
      expect(PlayerLogic.readable(const Color(0xFF0A0A0C), general: true),
          AppColors.red);
    });

    test('en rock los tonos fríos quedan en rojo; los cálidos se aclaran', () {
      expect(PlayerLogic.readable(const Color(0xFF1040C0), general: false),
          AppColors.red);
      final warm = PlayerLogic.readable(const Color(0xFF802000), general: false);
      expect(warm, isNot(AppColors.red));
      final l = HSLColor.fromColor(warm).lightness;
      expect(l, inInclusiveRange(0.5, 0.64));
    });

    test('en Pulso un azul se mezcla con el violeta', () {
      final c = PlayerLogic.readable(const Color(0xFF1040C0), general: true);
      expect(c, isNot(AppColors.red));
      final hue = HSLColor.fromColor(c).hue;
      expect(hue, inInclusiveRange(220, 270));
    });

    test('el color sale de la carátula de Deezer si ya llegó', () {
      final s = Song(title: 'Lithium', artist: 'Nirvana', image: 'yt.jpg');
      expect(PlayerLogic.accentUrl(s, 'dz.jpg'), 'dz.jpg');
      expect(PlayerLogic.accentUrl(s, ''), 'yt.jpg');
    });
  });

  test('datos de la canción y color desde los proveedores', () async {
    final song = Song(title: 'Lithium', artist: 'Nirvana', image: 'yt.jpg');
    const info = TrackInfo(
        title: 'Lithium', artist: 'Nirvana', album: 'Nevermind');
    final c = ProviderContainer(overrides: [
      musicModeProvider.overrideWithValue(MusicMode.rock),
      songArtProvider(song).overrideWith((ref) async => 'https://dz/cover.jpg'),
      trackInfoProvider((artist: 'Nirvana', title: 'Lithium'))
          .overrideWith((ref) async => info),
      coverColorProvider('https://dz/cover.jpg')
          .overrideWith((ref) async => const Color(0xFF802000)),
    ]);
    addTearDown(c.dispose);
    c.listen(playerTrackProvider(song), (_, __) {});
    await c.read(songArtProvider(song).future);
    await c.read(
        trackInfoProvider((artist: 'Nirvana', title: 'Lithium')).future);
    final t = c.read(playerTrackProvider(song));
    expect(t.art, 'https://dz/cover.jpg');
    expect(t.info?.album, 'Nevermind');

    final url = PlayerLogic.accentUrl(song, t.art);
    c.listen(playerAccentProvider(url), (_, __) {});
    await c.read(coverColorProvider(url).future);
    expect(c.read(playerAccentProvider(url)), isNot(AppColors.red));
  });
}
