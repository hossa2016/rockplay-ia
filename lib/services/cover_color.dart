import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'data_saver.dart';
import 'app_log.dart';
import '../core/lru_map.dart';

/// Tres colores de una portada para el fondo del estilo Cristal:
/// [a] el principal, [b] un segundo tono (o una variante del primero) y
/// [c] uno oscuro para la parte de abajo.
class CoverPalette {
  final Color a, b, c;
  const CoverPalette(this.a, this.b, this.c);

  static CoverPalette lerp(CoverPalette x, CoverPalette y, double t) =>
      CoverPalette(Color.lerp(x.a, y.a, t)!, Color.lerp(x.b, y.b, t)!,
          Color.lerp(x.c, y.c, t)!);

  @override
  bool operator ==(Object other) =>
      other is CoverPalette && other.a == a && other.b == b && other.c == c;

  @override
  int get hashCode => Object.hash(a, b, c);
}

/// Color dominante (oscurecido) de una portada, calculado una vez y guardado.
class CoverColor {
  static final Map<String, Color?> _cache = LruMap<String, Color?>(300);
  static final Map<String, Future<Color?>> _pending = <String, Future<Color?>>{};

  static Color? peek(String url) => _cache[url];

  static Future<Color?> of(String url) {
    if (url.isEmpty) return Future<Color?>.value(null);
    if (_cache.containsKey(url)) return Future<Color?>.value(_cache[url]);
    return _pending[url] ??= _compute(url).then((c) {
      _cache[url] = c;
      _pending.remove(url);
      return c;
    });
  }

  static final Map<String, CoverPalette?> _pals =
      LruMap<String, CoverPalette?>(120);
  static final Map<String, Future<CoverPalette?>> _palPending =
      <String, Future<CoverPalette?>>{};

  static CoverPalette? palettePeek(String url) => _pals[url];

  /// Paleta de 3 colores para el fondo; null si la portada es gris o no se
  /// pudo leer (entonces el fondo usa los colores de la app).
  static Future<CoverPalette?> paletteOf(String url) {
    if (url.isEmpty) return Future<CoverPalette?>.value(null);
    if (_pals.containsKey(url)) return Future<CoverPalette?>.value(_pals[url]);
    return _palPending[url] ??= _pixels(url).then((px) {
      final p = px == null ? null : pickPalette(px);
      _pals[url] = p;
      _palPending.remove(url);
      return p;
    });
  }

  /// Elige la paleta de unos píxeles RGBA (la portada reducida a 16×16).
  /// Agrupa por tono en 12 sectores de 30° y se queda con los dos más
  /// fuertes que estén separados al menos 60°.
  static CoverPalette? pickPalette(Uint8List px) {
    final w = List<double>.filled(12, 0);
    final r = List<double>.filled(12, 0);
    final g = List<double>.filled(12, 0);
    final b = List<double>.filled(12, 0);
    var total = 0.0, vivid = 0.0;
    for (var i = 0; i + 3 < px.length; i += 4) {
      final c = Color.fromARGB(255, px[i], px[i + 1], px[i + 2]);
      final h = HSVColor.fromColor(c);
      final wt = h.saturation * h.saturation * h.value;
      total += 1;
      if (h.saturation < 0.18 || h.value < 0.12) continue;
      vivid += 1;
      final k = (h.hue / 30).floor() % 12;
      w[k] += wt;
      r[k] += px[i] * wt;
      g[k] += px[i + 1] * wt;
      b[k] += px[i + 2] * wt;
    }
    // Casi sin color (portada gris o en blanco y negro).
    if (total == 0 || vivid / total < 0.06) return null;
    var top = 0;
    for (var k = 1; k < 12; k++) {
      if (w[k] > w[top]) top = k;
    }
    if (w[top] <= 0) return null;
    int? second;
    for (var k = 0; k < 12; k++) {
      final d = (k - top).abs();
      if (math.min(d, 12 - d) < 2 || w[k] < w[top] * 0.12) continue;
      if (second == null || w[k] > w[second]) second = k;
    }
    Color avg(int k) => Color.fromARGB(255, (r[k] / w[k]).round(),
        (g[k] / w[k]).round(), (b[k] / w[k]).round());
    HSLColor tone(Color c, double light) {
      final h = HSLColor.fromColor(c);
      return h
          // Mínimo 55 %: con portadas apagadas (beige, sepia) el fondo
          // casi no se notaba.
          .withSaturation(h.saturation.clamp(0.55, 0.85))
          .withLightness(light);
    }

    final main = avg(top);
    final a = tone(main, 0.50).toColor();
    final bc = second == null
        ? tone(main, 0.62).withHue((HSLColor.fromColor(main).hue + 25) % 360)
        : tone(avg(second), 0.55);
    final c = tone(main, 0.20).toColor();
    return CoverPalette(a, bc.toColor(), c);
  }

  /// La portada reducida a 16×16 en RGBA (la misma copia en disco que se
  /// muestra). null sin imágenes con datos móviles o si falla.
  static Future<Uint8List?> _pixels(String url) async {
    try {
      Uint8List? bytes;
      final p = await DataSaver.instance.image(url);
      if (p is FileImage) {
        bytes = await p.file.readAsBytes();
      } else if (p is MemoryImage) {
        bytes = p.bytes;
      } else if (p == null) {
        return null;
      } else {
        final r = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 8));
        if (r.statusCode != 200 || r.bodyBytes.isEmpty) return null;
        bytes = r.bodyBytes;
      }
      if (bytes.isEmpty) return null;
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 16);
      final frame = await codec.getNextFrame();
      final data =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data?.buffer.asUint8List();
    } catch (err) {
      AppLog.w('cover_color', err);
      return null;
    }
  }

  static Future<Color?> _compute(String url) async {
    try {
      final px = await _pixels(url);
      if (px == null) return null;
      double rs = 0, gs = 0, bs = 0, ws = 0;
      for (var i = 0; i + 3 < px.length; i += 4) {
        final r0 = px[i] / 255, g0 = px[i + 1] / 255, b0 = px[i + 2] / 255;
        final mx = [r0, g0, b0].reduce((a, b) => a > b ? a : b);
        final mn = [r0, g0, b0].reduce((a, b) => a < b ? a : b);
        final sat = mx == 0 ? 0.0 : (mx - mn) / mx;
        final w = 0.1 + sat * sat * mx; // favorece colores vivos
        rs += r0 * w;
        gs += g0 * w;
        bs += b0 * w;
        ws += w;
      }
      if (ws == 0) return null;
      final c = Color.fromARGB(
          255, (rs / ws * 255).round(), (gs / ws * 255).round(), (bs / ws * 255).round());
      final hsl = HSLColor.fromColor(c);
      return hsl
          // Sin mínimo: una portada gris debe seguir siendo gris (así el
          // reproductor usa el color de marca y no un azul inventado).
          .withSaturation(hsl.saturation.clamp(0.0, 0.85))
          .withLightness(0.22)
          .toColor();
    } catch (err) {
      AppLog.w('cover_color', err);
      return null;
    }
  }
}
