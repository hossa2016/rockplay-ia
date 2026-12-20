import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/ai_client.dart';
import '../../services/ai_json.dart';
import '../../services/app_log.dart';
import '../../services/playback_service.dart';
import '../../services/prefs.dart';
import '../../services/rehearsal_session.dart';

export '../../services/rehearsal_session.dart' show RehearsalSession;

/// «Modo ensayo»: acordes por IA (guardados 30 días), velocidad, tono y
/// bucle A–B del reproductor.
abstract interface class RehearsalRepository {
  RehearsalSession get session;

  /// Tonalidad, BPM, afinación y acordes; null si la IA no la conoce.
  Future<Map?> info(Song s);
  Future<bool> rateAvailable();
  Future<bool> setRate(double speed, double pitch);
  Future<void> seek(Duration d);
  void warn(Object e);

  static double pitchOf(int semitones) => math.pow(2, semitones / 12).toDouble();
}

class AppRehearsalRepository implements RehearsalRepository {
  const AppRehearsalRepository();
  static const _days = Duration(days: 30);

  @override
  RehearsalSession get session => RehearsalSession.instance;

  static String _ck(Song s) =>
      'rehearsal_${s.artist.toLowerCase()}|${s.title.toLowerCase()}';

  @override
  Future<Map?> info(Song s) async {
    dynamic j;
    // Caché: la misma canción no vuelve a gastar IA (30 días).
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_ck(s));
      if (raw != null) {
        final m = jsonDecode(raw) as Map;
        if (DateTime.now().millisecondsSinceEpoch - (m['at'] as num) < _days.inMilliseconds) {
          j = m['j'];
        }
      }
    } catch (e) {
      AppLog.w('rehearsal_sheet', e);
    }
    if (j == null) {
      try {
        j = await AiJson.ask(
          feature: AiFeature.ensayo,
          'Eres profesor de guitarra. Respondes SOLO JSON. Si no conoces la '
              'canción con seguridad, pon "segura": false y deja vacío lo que no sepas.',
          'Canción: "${s.title}" de ${s.artist}.\n'
              'Formato: {"segura":true,"tonalidad":"Mi menor","bpm":120,'
              '"afinacion":"Estándar (E A D G B E)","dificultad":"fácil|media|difícil",'
              '"secciones":[{"nombre":"Intro","acordes":"Em - C - G - D"}],'
              '"consejo":"una frase para practicarla"}',
        );
        if (j is Map) {
          final sp = await Prefs.get();
          await sp.setString(
              _ck(s), jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'j': j}));
        }
      } catch (e) {
        AppLog.w('rehearsal_sheet', e);
      }
    }
    return j is Map ? j : null;
  }

  @override
  Future<bool> rateAvailable() => PlaybackService.instance.rateAvailable();

  @override
  Future<bool> setRate(double speed, double pitch) =>
      PlaybackService.instance.setRate(speed, pitch);

  @override
  Future<void> seek(Duration d) => PlaybackService.instance.seek(d);

  @override
  void warn(Object e) => AppLog.w('rehearsal_sheet', e);
}

final rehearsalRepositoryProvider =
    Provider<RehearsalRepository>((ref) => const AppRehearsalRepository());
