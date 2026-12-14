import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'data_saver.dart';
import 'prefs.dart';
import 'app_log.dart';

/// «Volumen parejo»: YouTube guarda cuánto suena cada video (loudnessDb,
/// 0 = nivel normal; positivo = más fuerte; negativo = más suave). Con ese
/// dato se baja lo muy fuerte y se sube lo bajito.
class LoudnessService {
  LoudnessService._();
  static final LoudnessService instance = LoudnessService._();

  static const String _prefKey = 'even_volume_v1';
  static const String _cacheKey = 'loudness_cache_v1';
  static final ValueNotifier<bool> on = ValueNotifier<bool>(true);

  final Map<String, double> _cache = <String, double>{};
  final Map<String, Future<double?>> _pending = <String, Future<double?>>{};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final sp = await Prefs.get();
      on.value = sp.getBool(_prefKey) ?? true;
      final raw = sp.getString(_cacheKey);
      if (raw != null) {
        (jsonDecode(raw) as Map).forEach((k, v) {
          if (v is num) _cache[k as String] = v.toDouble();
        });
      }
    } catch (e) { AppLog.w('loudness_service', e); }
  }

  Future<void> set(bool v) async {
    on.value = v;
    try {
      final sp = await Prefs.get();
      await sp.setBool(_prefKey, v);
    } catch (e) { AppLog.w('loudness_service', e); }
  }

  Future<void> _saveCache() async {
    try {
      // Máximo 800 canciones recordadas.
      while (_cache.length > 800) {
        _cache.remove(_cache.keys.first);
      }
      final sp = await Prefs.get();
      await sp.setString(_cacheKey, jsonEncode(_cache));
    } catch (e) { AppLog.w('loudness_service', e); }
  }

  double? cached(String videoId) => _cache[videoId];

  /// Nivel del video en dB (null si YouTube no lo dio).
  Future<double?> loudnessDb(String videoId) {
    if (videoId.isEmpty) return Future.value(null);
    final c = _cache[videoId];
    if (c != null) return Future.value(c);
    return _pending[videoId] ??= _fetch(videoId).whenComplete(() => _pending.remove(videoId));
  }

  Future<double?> _fetch(String id) async {
    // Con datos móviles no se pide: es una respuesta grande de YouTube solo
    // para leer un número. Se calcula cuando haya Wi-Fi (lo guardado sirve
    // siempre).
    if (!await DataSaver.instance.onWifi()) return null;
    const clients = <Map<String, dynamic>>[
      {
        'name': 'ANDROID_VR',
        'n': '28',
        'v': '1.60.19',
        'ua': 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
        'extra': {'androidSdkVersion': 32, 'osName': 'Android', 'osVersion': '12L'},
      },
      {
        'name': 'IOS',
        'n': '5',
        'v': '20.10.4',
        'ua': 'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
        'extra': {'deviceMake': 'Apple', 'deviceModel': 'iPhone16,2', 'osName': 'iPhone', 'osVersion': '18.3.2.22D82'},
      },
    ];
    for (final c in clients) {
      try {
        final body = jsonEncode({
          'videoId': id,
          'context': {
            'client': {
              'clientName': c['name'],
              'clientVersion': c['v'],
              'hl': 'es',
              'gl': 'CO',
              ...(c['extra'] as Map<String, dynamic>),
            }
          },
        });
        final r = await http
            .post(
              Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
              headers: {
                'Content-Type': 'application/json',
                'User-Agent': c['ua'] as String,
                'X-YouTube-Client-Name': c['n'] as String,
                'X-YouTube-Client-Version': c['v'] as String,
              },
              body: body,
            )
            .timeout(const Duration(seconds: 8));
        if (r.statusCode != 200) continue;
        final j = jsonDecode(r.body);
        final a = (j is Map) ? (j['playerConfig']?['audioConfig']) : null;
        final db = a is Map ? (a['loudnessDb'] as num?)?.toDouble() : null;
        if (db != null) {
          _cache[id] = db;
          unawaited(_saveCache());
          return db;
        }
      } catch (e) { AppLog.w('loudness_service', e); }
    }
    return null;
  }

  /// Para el reproductor de YouTube (que ya baja lo muy fuerte a 0 dB):
  /// lo fuerte baja apenas 2 dB para que lo bajito no se note tanto.
  static double embedFactor(double db) {
    const target = -2.0;
    final level = db > 0 ? 0.0 : db;
    if (level <= target) return 1;
    return math.pow(10, (target - level) / 20).toDouble();
  }

  /// Para archivos guardados (sin el ajuste de YouTube): factor de volumen
  /// (≤1) y refuerzo en dB (≥0) para subir lo bajito.
  static (double, double) fileAdjust(double db) {
    const target = -2.0;
    if (db > target) {
      return (math.pow(10, (target - db) / 20).toDouble(), 0);
    }
    return (1, math.min(target - db, 8));
  }
}
