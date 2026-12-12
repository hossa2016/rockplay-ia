import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/sound_style.dart';

void main() {
  const bg = Color(0xFF101010);
  const red = Color(0xFFCC2222);

  test('metal oscurece el fondo; acústico lo aclara y abre la letra', () {
    final metal = SoundStyle.of('Metal');
    final acu = SoundStyle.of('Acústico');
    expect(metal.tint(red, bg).computeLuminance(),
        lessThan(red.computeLuminance()));
    expect(acu.lyricsFirst, isTrue);
    expect(metal.lyricsFirst, isFalse);
  });

  test('un preajuste sin estilo deja todo igual', () {
    final n = SoundStyle.of('Rock');
    expect(n.tint(red, bg), red);
    expect(n.saturation, 1);
    expect(n.label, '');
  });
}
