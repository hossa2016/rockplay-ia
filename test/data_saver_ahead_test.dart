import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/data_saver.dart';

void main() {
  test('con datos móviles se prepara una sola canción por adelantado', () {
    expect(DataSaver.aheadFor(wifi: true), 3);
    expect(DataSaver.aheadFor(wifi: false), 1);
  });
}
