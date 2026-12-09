/// Normalización de texto compartida para comparar nombres de artistas y
/// canciones. Antes había ~15 versiones con reglas distintas: unas quitaban
/// tildes y otras no, y «Heroes del Silencio» no coincidía con «Héroes».
class TextNorm {
  TextNorm._();

  static const String _from = 'áàäâãåéèëêíìïîóòöôõúùüûñçý';
  static const String _to = 'aaaaaaeeeeiiiiooooouuuuncy';

  /// Minúsculas, sin tildes y solo letras/números (sin espacios).
  /// Rápido: se usa con miles de canciones, sin expresiones por letra.
  static String fold(String s) {
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      if ((r >= 97 && r <= 122) || (r >= 48 && r <= 57)) {
        b.writeCharCode(r);
      } else if (r > 127) {
        final i = _from.indexOf(String.fromCharCode(r));
        if (i >= 0) b.write(_to[i]);
      }
    }
    return b.toString();
  }

  /// Como [fold] pero conserva los espacios (uno solo entre palabras).
  static String words(String s) {
    final b = StringBuffer();
    var space = false;
    for (final r in s.toLowerCase().runes) {
      String? c;
      if ((r >= 97 && r <= 122) || (r >= 48 && r <= 57)) {
        c = String.fromCharCode(r);
      } else if (r > 127) {
        final i = _from.indexOf(String.fromCharCode(r));
        if (i >= 0) c = _to[i];
      } else if (r == 32 || r == 9 || r == 45 || r == 95) {
        space = b.isNotEmpty;
        continue;
      }
      if (c == null) continue;
      if (space) b.write(' ');
      space = false;
      b.write(c);
    }
    return b.toString();
  }

  /// Nombre «comparable»: sin lo que va entre paréntesis/corchetes, sin lo
  /// que sigue a « - », sin «The» inicial, sin tildes ni signos.
  static String key(String s) => fold(s
      .toLowerCase()
      .replaceAll(RegExp(r'[\[\(][^\]\)]*[\]\)]'), ' ')
      .replaceAll(RegExp(r'\s+-\s+.*$'), '')
      .trim()
      .replaceAll(RegExp(r'^the\s+'), ''));
}
