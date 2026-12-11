import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/key_vault.dart';
import 'package:rockplay/services/stream_resolver.dart';

void main() {
  test('lo nuevo se cifra con AES-256-GCM (v3)', () async {
    final box = await KeyVault.seal('{"a":"b"}', 'clave');
    expect(box['v'], '3');
    expect(base64Len(box['iv']!), 12);
    expect(base64Len(box['tag']!), 16);
    expect(await KeyVault.open(box, 'clave'), '{"a":"b"}');
  });

  test('una caja v3 alterada no se abre', () async {
    final box = await KeyVault.seal('{"a":"b"}', 'clave');
    final ct = box['ct']!;
    final bad = {...box, 'ct': (ct[0] == 'A' ? 'B' : 'A') + ct.substring(1)};
    expect(await KeyVault.open(bad, 'clave'), isNull);
    expect(await KeyVault.open({...box, 'v': '2'}, 'clave'), isNull);
  });

  test('una copia hecha con la versión anterior (v2) se sigue abriendo', () async {
    // Generada con el KeyVault de antes de pasar a AES-GCM.
    const old = {
      'v': '2',
      'it': '300000',
      'salt': 'iXZivR6VMCyjHNuz318nOw==',
      'iv': '+KBjXE6fLl8bOnmQPEXvBA==',
      'ct': 'ndvJTHXUIwQWW2QYKKDMx8etlkKdCdjFfVT3',
      'tag': 'F4WhNCUd3p1uOgH5eHJT/1McQ0jofPAPWrABP1uPCa4=',
    };
    expect(await KeyVault.open(old, 'clave-de-antes'), '{"ai_groq_key":"gsk_viejo"}');
    expect(await KeyVault.open(old, 'otra'), isNull);
  });

  test('audio de servidores de terceros: solo https', () {
    Uri? s(String u) => StreamResolver.safeAudioUri(Uri.tryParse(u));
    expect(s('https://inv.example/videoplayback?id=1'), isNotNull);
    expect(s('http://inv.example/videoplayback?id=1'), isNull);
    expect(s('file:///data/x.m4a'), isNull);
    expect(s('https:///sin-host'), isNull);
  });
}

int base64Len(String b) => (b.length * 3 ~/ 4) - '='.allMatches(b).length;
