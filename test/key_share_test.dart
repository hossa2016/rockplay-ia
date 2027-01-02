import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/key_share.dart';
import 'package:rockplay/services/key_vault.dart';

void main() {
  const keys = {'ai_groq_key': 'gsk_abc123', 'ai_gemini_key': 'AIzaXYZ'};

  test('código de claves: ida y vuelta, y clave corta equivocada', () async {
    final code = await KeyShare.pack(keys, 'ABCD-EFGH-JKMN');
    expect(code.startsWith('rpk2.'), isTrue);
    expect(KeyShare.find('Mis claves: $code (no la compartas)'), code);
    expect(await KeyShare.unpack(code, 'abcd efgh jkmn'), keys);
    expect(await KeyShare.unpack(code, 'ABCDEFGHJKMX'), isNull);
    expect(await KeyShare.unpack('rpk2.dañado', 'ABCDEFGHJKMN'), isNull);
  });

  test('el código vence a las 24 horas', () async {
    final t0 = DateTime(2026, 12, 1, 10);
    final code = await KeyShare.pack(keys, 'ABCDEFGHJKMN', now: t0);
    expect(
        await KeyShare.unpack(code, 'ABCDEFGHJKMN',
            now: t0.add(const Duration(hours: 23))),
        keys);
    expect(
        await KeyShare.unpack(code, 'ABCDEFGHJKMN',
            now: t0.add(const Duration(hours: 25))),
        isNull);
  });

  test('los códigos rpk1 de antes ya no se aceptan', () async {
    // Así los armaba la versión anterior: clave corta y sin vencimiento.
    final box = await KeyVault.seal(jsonEncode(keys), 'ABCDEFGH');
    final code =
        'rpk1.${base64Url.encode(utf8.encode(jsonEncode(box))).replaceAll('=', '')}';
    expect(KeyShare.find('hola $code'), code);
    expect(await KeyShare.unpack(code, 'ABCD-EFGH'), isNull);
  });

  test('clave corta: 12 caracteres fáciles de dictar', () {
    final p = KeyShare.newPin();
    expect(p.length, 12);
    expect(RegExp(r'^[A-HJKMNP-Z2-9]{12}$').hasMatch(p), isTrue);
    expect(KeyShare.showPin('ABCDEFGHJKMN'), 'ABCD-EFGH-JKMN');
    expect(KeyShare.showPin('ABCDEFGH'), 'ABCD-EFGH');
  });
}
