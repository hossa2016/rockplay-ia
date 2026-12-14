import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/phone_guide.dart';

void main() {
  test('reconoce los teléfonos con el sistema de Xiaomi', () {
    expect(PhoneGuide.isXiaomiMaker('Xiaomi'), isTrue);
    expect(PhoneGuide.isXiaomiMaker('Redmi'), isTrue);
    expect(PhoneGuide.isXiaomiMaker('POCO'), isTrue);
    expect(PhoneGuide.isXiaomiMaker('samsung'), isFalse);
    expect(PhoneGuide.isXiaomiMaker(''), isFalse);
  });
}
