import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart' show Mac, SecretBox, SecretKey;
import 'package:flutter/foundation.dart';
import 'app_log.dart';

/// Cifra un texto con una contraseña, para guardar las claves de IA en la
/// copia de seguridad sin que se puedan leer.
///
/// - v3 (lo que se escribe ahora): PBKDF2-HMAC-SHA256 con 300.000
///   iteraciones y sal aleatoria de 16 bytes → clave de 32 bytes para
///   AES-256-GCM (cifrado estándar con autenticación incluida; nonce
///   aleatorio de 12 bytes).
/// - v1 y v2 (copias y códigos viejos) solo se leen: flujo HMAC-SHA256 en
///   modo contador más HMAC-SHA256 sobre iv ‖ texto cifrado.
/// Si la contraseña es otra o el archivo se tocó, [open] devuelve null.
class KeyVault {
  KeyVault._();

  /// v1 (copias viejas): 40.000 iteraciones y 64 bytes derivados.
  static const int _iterationsV1 = 40000;

  /// v2 y v3: 300.000 iteraciones y un solo bloque de 32 bytes; las claves de
  /// cifrado y de etiqueta salen de él con HMAC (mismo costo que 150.000
  /// de la v1 por bloque, el doble de difícil de adivinar por fuerza bruta).
  static const int _iterations = 300000;

  /// Cifra [plain]. Corre en otro isolate para no trabar la pantalla.
  static Future<Map<String, String>> seal(String plain, String password) =>
      compute(_seal, [plain, password]);

  /// Descifra lo que produjo [seal]. Null si la contraseña no es la correcta.
  static Future<String?> open(Map<String, dynamic> box, String password) =>
      compute(_open, [box, password]);
}

Uint8List _rand(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

Uint8List _pbkdf2(List<int> pass, List<int> salt, int iter, int len) {
  final mac = Hmac(sha256, pass);
  final out = BytesBuilder();
  var block = 1;
  while (out.length < len) {
    final first = <int>[...salt, (block >> 24) & 255, (block >> 16) & 255,
        (block >> 8) & 255, block & 255];
    var u = mac.convert(first).bytes;
    final t = List<int>.from(u);
    for (var i = 1; i < iter; i++) {
      u = mac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.add(t);
    block++;
  }
  return Uint8List.fromList(out.toBytes().sublist(0, len));
}

Uint8List _stream(List<int> key, List<int> iv, List<int> data) {
  final mac = Hmac(sha256, key);
  final out = Uint8List(data.length);
  var counter = 0;
  for (var off = 0; off < data.length; off += 32) {
    final ks = mac.convert(<int>[...iv, (counter >> 24) & 255,
        (counter >> 16) & 255, (counter >> 8) & 255, counter & 255]).bytes;
    for (var j = 0; j < 32 && off + j < data.length; j++) {
      out[off + j] = data[off + j] ^ ks[j];
    }
    counter++;
  }
  return out;
}

(List<int>, List<int>) _keysV2(List<int> pass, List<int> salt, int iter) {
  final master = _pbkdf2(pass, salt, iter, 32);
  final h = Hmac(sha256, master);
  return (h.convert(utf8.encode('rp-enc')).bytes, h.convert(utf8.encode('rp-mac')).bytes);
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}

/// AES-256-GCM; los datos extra atan la caja a esta versión.
final DartAesGcm _gcm = DartAesGcm(secretKeyLength: 32);
final List<int> _aad = utf8.encode('rockplay-keyvault-v3');

Future<Map<String, String>> _seal(List<Object> args) async {
  final plain = args[0] as String;
  final pass = utf8.encode(args[1] as String);
  final salt = _rand(16);
  final iv = _rand(12);
  final key = _pbkdf2(pass, salt, KeyVault._iterations, 32);
  final box = await _gcm.encrypt(utf8.encode(plain),
      secretKey: SecretKey(key), nonce: iv, aad: _aad);
  final ct = box.cipherText;
  final tag = box.mac.bytes;
  return {
    'v': '3',
    'it': '${KeyVault._iterations}',
    'salt': base64Encode(salt),
    'iv': base64Encode(iv),
    'ct': base64Encode(ct),
    'tag': base64Encode(tag),
  };
}

Future<String?> _open(List<Object> args) async {
  try {
    final box = args[0] as Map<String, dynamic>;
    final pass = utf8.encode(args[1] as String);
    final salt = base64Decode(box['salt'] as String);
    final iv = base64Decode(box['iv'] as String);
    final ct = base64Decode(box['ct'] as String);
    final tag = base64Decode(box['tag'] as String);
    final v = '${box['v']}';
    final it = int.tryParse('${box['it']}') ?? KeyVault._iterations;
    // Tope: un código malicioso no puede congelar el teléfono.
    if ((v == '2' || v == '3') && (it < 10000 || it > 600000)) return null;
    if (v == '3') {
      if (iv.length != 12 || tag.length != 16) return null;
      final key = _pbkdf2(pass, salt, it, 32);
      try {
        final plain = await _gcm.decrypt(SecretBox(ct, nonce: iv, mac: Mac(tag)),
            secretKey: SecretKey(key), aad: _aad);
        return utf8.decode(plain);
      } catch (_) {
        return null; // contraseña equivocada o caja alterada
      }
    }
    final List<int> enc, auth;
    if (v == '2') {
      final k = _keysV2(pass, salt, it);
      enc = k.$1;
      auth = k.$2;
    } else {
      final k = _pbkdf2(pass, salt, KeyVault._iterationsV1, 64);
      enc = k.sublist(0, 32);
      auth = k.sublist(32);
    }
    final want = Hmac(sha256, auth).convert([...iv, ...ct]).bytes;
    if (!_same(want, tag)) return null;
    return utf8.decode(_stream(enc, iv, ct));
  } catch (err) {
    AppLog.w('key_vault', err);
    return null;
  }
}
