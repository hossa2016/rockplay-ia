import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/key_share.dart';

void main() {
  test('código de claves: ida y vuelta, y clave corta equivocada', () async {
    final keys = {'ai_groq_key': 'gsk_abc123', 'ai_gemini_key': 'AIzaXYZ'};
    final code = await KeyShare.pack(keys, 'ABCD-EFGH');
    expect(code.startsWith(KeyShare.prefix), isTrue);
    expect(KeyShare.find('Mis claves: $code (no la compartas)'), code);
    expect(await KeyShare.unpack(code, 'abcd efgh'), keys);
    expect(await KeyShare.unpack(code, 'ABCDEFGX'), isNull);
    expect(await KeyShare.unpack('rpk1.dañado', 'ABCDEFGH'), isNull);
  });

  test('clave corta: 8 caracteres fáciles de dictar', () {
    final p = KeyShare.newPin();
    expect(p.length, 8);
    expect(RegExp(r'^[A-HJKMNP-Z2-9]{8}$').hasMatch(p), isTrue);
    expect(KeyShare.showPin('ABCDEFGH'), 'ABCD-EFGH');
  });
}
