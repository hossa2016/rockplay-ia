import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/radio/radio_screen.dart';

void main() {
  test('título de la lista según modo y país', () {
    expect(RadioLogic.listTitle(colombia: true, general: false), 'Rock en Colombia');
    expect(RadioLogic.listTitle(colombia: false, general: false), 'Rock en el mundo');
    expect(RadioLogic.listTitle(colombia: true, general: true), 'Populares en Colombia');
    expect(RadioLogic.listTitle(colombia: false, general: true), 'Populares en el mundo');
  });
}
