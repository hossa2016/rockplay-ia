import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ai_client.dart';
import 'ai_json.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Un concierto guardado desde un texto compartido (flyer, post, chat).
class Flyer {
  final String band, venue, city, time;
  final DateTime? date;
  final String raw;
  const Flyer(
      {required this.band,
      this.venue = '',
      this.city = '',
      this.time = '',
      this.date,
      this.raw = ''});

  Map<String, dynamic> toJson() => {
        'b': band,
        'v': venue,
        'c': city,
        't': time,
        'd': date?.toIso8601String(),
        'r': raw.length > 500 ? raw.substring(0, 500) : raw,
      };

  static Flyer fromJson(Map j) => Flyer(
        band: '${j['b'] ?? ''}',
        venue: '${j['v'] ?? ''}',
        city: '${j['c'] ?? ''}',
        time: '${j['t'] ?? ''}',
        date: DateTime.tryParse('${j['d'] ?? ''}'),
        raw: '${j['r'] ?? ''}',
      );
}

/// «Buzón de flyers»: en Instagram, WhatsApp o el navegador eliges
/// Compartir › RockPlay IA con el texto de un concierto y queda en tu agenda.
class FlyerInbox {
  FlyerInbox._();
  static const MethodChannel _ch = MethodChannel('rockplay/capture');
  static const String _key = 'flyers_v1';

  /// Texto compartido pendiente (o null). Se entrega una sola vez.
  static Future<String?> take() async {
    try {
      final t = await _ch.invokeMethod<String>('sharedText');
      return (t == null || t.trim().isEmpty) ? null : t.trim();
    } catch (err) {
      AppLog.w('flyer_inbox', err);
      return null;
    }
  }

  /// Imagen compartida pendiente (ruta del archivo) o null.
  static Future<String?> takeImage() async {
    try {
      return await _ch.invokeMethod<String>('sharedImage');
    } catch (err) {
      AppLog.w('flyer_inbox', err);
      return null;
    }
  }

  /// Lee el texto de una foto de flyer en el teléfono (sin internet).
  static Future<String> readImage(String path) async {
    final rec = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final r = await rec.processImage(InputImage.fromFilePath(path));
      return r.text.trim();
    } catch (err) {
      AppLog.w('flyer_inbox', err);
      return '';
    } finally {
      await rec.close();
    }
  }

  static const _months = {
    'ene': 1, 'feb': 2, 'mar': 3, 'abr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'ago': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dic': 12,
  };

  /// Fecha sin IA: «15/03», «15-03-2027» o «15 de marzo».
  static DateTime? guessDate(String text, {DateTime? now}) {
    final n = now ?? DateTime.now();
    DateTime fix(int d, int m, int? y) {
      var dt = DateTime(y ?? n.year, m, d);
      if (y == null && dt.isBefore(DateTime(n.year, n.month, n.day))) {
        dt = DateTime(n.year + 1, m, d);
      }
      return dt;
    }

    final a = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?\b').firstMatch(text);
    if (a != null) {
      final d = int.parse(a.group(1)!), m = int.parse(a.group(2)!);
      var y = a.group(3) == null ? null : int.parse(a.group(3)!);
      if (y != null && y < 100) y += 2000;
      if (d >= 1 && d <= 31 && m >= 1 && m <= 12) return fix(d, m, y);
    }
    final b = RegExp(r'\b(\d{1,2})\s+de\s+([a-záéíóú]{3,})', caseSensitive: false)
        .firstMatch(text);
    if (b != null) {
      final m = _months[b.group(2)!.toLowerCase().substring(0, 3)];
      final d = int.parse(b.group(1)!);
      if (m != null && d >= 1 && d <= 31) return fix(d, m, null);
    }
    return null;
  }

  /// Lee el texto con la IA (si hay clave) y si no, con reglas simples.
  static Future<Flyer> parse(String text) async {
    try {
      final now = DateTime.now();
      final j = await AiJson.ask(
        'Extraes datos de anuncios de conciertos. Respondes SOLO JSON. '
            'No inventes: deja vacío lo que no esté en el texto.',
        'Hoy es ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.\n'
            'Texto:\n${text.length > 2500 ? text.substring(0, 2500) : text}\n'
            'Formato: {"banda":"","lugar":"","ciudad":"","fecha":"AAAA-MM-DD","hora":"HH:MM"}',
        feature: AiFeature.conciertos,
      );
      if (j is Map && '${j['banda'] ?? ''}'.trim().isNotEmpty) {
        return Flyer(
          band: '${j['banda']}'.trim(),
          venue: '${j['lugar'] ?? ''}'.trim(),
          city: '${j['ciudad'] ?? ''}'.trim(),
          time: '${j['hora'] ?? ''}'.trim(),
          date: DateTime.tryParse('${j['fecha'] ?? ''}') ?? guessDate(text),
          raw: text,
        );
      }
    } catch (e) { AppLog.w('flyer_inbox', e); }
    final first = text.split('\n').map((l) => l.trim()).firstWhere(
        (l) => l.isNotEmpty && !l.startsWith('http'),
        orElse: () => '');
    return Flyer(
        band: first.length > 60 ? first.substring(0, 60) : first,
        date: guessDate(text),
        raw: text);
  }

  static Future<List<Flyer>> all() async {
    final sp = await Prefs.get();
    try {
      final l = jsonDecode(sp.getString(_key) ?? '[]') as List;
      return [for (final e in l) if (e is Map) Flyer.fromJson(e)];
    } catch (err) {
      AppLog.w('flyer_inbox', err);
      return [];
    }
  }

  /// Próximos (sin los que ya pasaron hace más de un día).
  static Future<List<Flyer>> upcoming() async {
    final limit = DateTime.now().subtract(const Duration(days: 1));
    final l = (await all()).where((f) => f.date == null || f.date!.isAfter(limit)).toList()
      ..sort((a, b) => (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)));
    return l;
  }

  static Future<void> _save(List<Flyer> l) async {
    final sp = await Prefs.get();
    await sp.setString(_key, jsonEncode([for (final f in l.take(60)) f.toJson()]));
  }

  static Future<void> add(Flyer f) async => _save([f, ...await upcoming()]);

  static Future<void> remove(Flyer f) async {
    final l = await all();
    l.removeWhere((x) => x.band == f.band && x.date == f.date && x.venue == f.venue);
    await _save(l);
  }
}
