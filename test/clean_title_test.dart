import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/track_info_service.dart';

void main() {
  test('cleanTitle conserva paréntesis que son parte del nombre', () {
    expect(TrackInfoService.cleanTitle('S.O.S. (Sawed off Shotgun)'),
        'S.O.S. (Sawed off Shotgun)');
  });
  test('cleanTitle quita ruido', () {
    expect(TrackInfoService.cleanTitle('Mr. Brightside (Remastered 2004)'),
        'Mr. Brightside');
    expect(TrackInfoService.cleanTitle('Song [Official Video]'), 'Song');
    expect(TrackInfoService.cleanTitle('Song (2011)'), 'Song');
    expect(TrackInfoService.cleanTitle('Song - Single Version'), 'Song');
  });
}
