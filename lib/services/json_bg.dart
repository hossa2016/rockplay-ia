import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Lee JSON grande fuera del hilo que dibuja la pantalla (al abrir la app
/// se leían de golpe cachés de cientos de KB y la pantalla se congelaba un
/// instante). Lo pequeño se lee directo: pasarlo a otro hilo cuesta más.
class JsonBg {
  JsonBg._();

  /// Desde cuántos caracteres conviene leer aparte.
  static const int threshold = 20000;

  static bool goesAside(String text) => text.length >= threshold;

  static Future<dynamic> decode(String text) =>
      goesAside(text) ? compute(_decode, text) : Future.value(jsonDecode(text));

  static dynamic _decode(String text) => jsonDecode(text);
}
