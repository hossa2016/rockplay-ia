import 'dart:async';
import 'dart:io';

/// Convierte un error en una frase para el usuario, sin nombres técnicos
/// («TimeoutException», «SocketException»…). El detalle va al registro.
String friendlyError(Object e) {
  if (e is TimeoutException) {
    return 'Tardó demasiado. Revisa tu conexión e inténtalo de nuevo.';
  }
  if (e is SocketException || e is HttpException) {
    return 'No hay conexión a internet. Inténtalo de nuevo en un momento.';
  }
  var t = '$e'.split('\n').first.trim();
  // «Exception: No se pudo guardar» → «No se pudo guardar».
  t = t.replaceFirst(RegExp(r'^[A-Za-z_]*(Exception|Error)\s*:\s*'), '');
  final technical = t.isEmpty ||
      RegExp(r'(Exception|Error|errno|Instance of|null check|\bhttps?://)',
              caseSensitive: false)
          .hasMatch(t);
  if (technical) return 'Algo falló. Inténtalo de nuevo en un momento.';
  return t;
}
