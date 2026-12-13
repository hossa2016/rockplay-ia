/// Formatos de números para mostrar (sin dependencias de pantallas: antes
/// vivían en la pantalla de descargas y 8 archivos la importaban solo por esto).
library;

/// Tamaño legible: «850 MB», «7,4 GB».
String sizeLabel(int b) {
  const mb = 1024 * 1024;
  if (b >= 1000 * mb) {
    return '${(b / (1024 * mb)).toStringAsFixed(1).replaceAll('.', ',')} GB';
  }
  return '${(b / mb).toStringAsFixed(b > 100 * mb ? 0 : 1).replaceAll('.', ',')} MB';
}

/// Número con punto de miles: 1885 → «1.885».
String thousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}
