import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/radio_service.dart';

void main() {
  test('Solo rock descarta emisoras de otros géneros', () {
    expect(RadioService.notRock('pop,rock,top 40'), isTrue); // LOS40
    expect(RadioService.notRock('News, Talk, rock'), isTrue); // W Radio
    expect(RadioService.notRock('rock,reggaeton'), isTrue);
  });

  test('el rock y sus variantes se quedan', () {
    expect(RadioService.notRock('rock,alternative,indie'), isFalse);
    expect(RadioService.notRock('pop rock,rock clásico'), isFalse);
    expect(RadioService.notRock('rock en español'), isFalse);
    expect(RadioService.notRock(''), isFalse);
  });
}
