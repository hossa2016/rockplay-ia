import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/ai_client.dart';
import '../../services/ai_settings.dart';
import '../../services/app_log.dart';
import '../../services/assistant_service.dart';
import '../../services/deezer_service.dart';
import '../../services/music_mode.dart';
import '../../services/playback_ui.dart';
import '../../services/playlist_service.dart';
import '../../services/prefs.dart';

export '../../services/ai_client.dart' show AiMessage, AiLimit, AiFailure;
export '../../services/assistant_service.dart' show AssistantResult;

/// Un mensaje del chat: del usuario o del asistente (con su lista).
class ChatMsg {
  final bool fromUser;
  final String text;
  final AssistantResult? result;
  ChatMsg(this.fromUser, this.text, [this.result]);

  Map<String, dynamic> toJson() => {
        'u': fromUser,
        't': text,
        if (result != null)
          'r': {
            'reply': result!.reply,
            'title': result!.title,
            'source': result!.source,
            'note': result!.note,
            'songs': [for (final x in result!.songs) x.toJson()],
            if (result!.why.isNotEmpty) 'why': result!.why,
          },
      };

  static ChatMsg fromJson(Map<String, dynamic> j) {
    final r = j['r'] as Map<String, dynamic>?;
    return ChatMsg(
      j['u'] == true,
      (j['t'] ?? '') as String,
      r == null
          ? null
          : AssistantResult(
              (r['reply'] ?? '') as String,
              (r['title'] ?? '') as String,
              [
                for (final x in (r['songs'] as List? ?? const []))
                  Song.fromJson(Map<String, dynamic>.from(x as Map)),
              ],
              (r['source'] ?? 'Reglas simples') as String,
              r['note'] as String?,
              {
                for (final e in ((r['why'] as Map?) ?? const {}).entries)
                  '${e.key}': '${e.value}'
              },
            ),
    );
  }
}

/// Todo lo que el Asistente necesita de fuera: la IA, la conversación
/// guardada, las listas del día por ánimo, portadas y listas guardadas.
abstract class AssistantRepository {
  Future<AssistantResult> ask(String text, List<AiMessage> history);

  Future<List<ChatMsg>> loadChat();
  Future<void> saveChat(List<ChatMsg> msgs);

  /// Lista de hoy para ese ánimo (null si no hay o no es un ánimo).
  Future<AssistantResult?> moodToday(String mood);
  Future<void> keepMood(String mood, AssistantResult r);

  /// Portada real de una canción ('' si no hay).
  Future<String> coverFor(String artist, String title);

  /// Guarda la lista en Mi música y devuelve el nombre que quedó.
  Future<String> savePlaylist(AssistantResult r);

  Future<void> loadAiSettings();
  bool get noKeys;
  bool get fromFriend;
  int get maxSongs;

  bool get generalMode;
  String get guideName;
  String byMode(String rock, String general);
}

class AppAssistantRepository implements AssistantRepository {
  @override
  Future<AssistantResult> ask(String text, List<AiMessage> history) =>
      AssistantService.instance.ask(text, history);

  // Conversación (una por modo): sobrevive a cerrar la app y a cambiar de
  // estilo o de modo. Se guardan las últimas 20 entradas.
  String get _chatKey => modeKey('assistant_chat_v1');

  @override
  Future<List<ChatMsg>> loadChat() async {
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_chatKey);
      if (raw == null) return [];
      return [
        for (final e in jsonDecode(raw) as List)
          ChatMsg.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> saveChat(List<ChatMsg> l) async {
    try {
      final sp = await Prefs.get();
      final keep = l.length > 20 ? l.sublist(l.length - 20) : l;
      await sp.setString(
          _chatKey, jsonEncode([for (final m in keep) m.toJson()]));
    } catch (e) {
      AppLog.w('asistente', e);
    }
  }

  // Listas de los botones de ánimo, guardadas por día (una por modo): tocar
  // el mismo ánimo el mismo día no vuelve a gastar cuota de IA. Solo se
  // guardan las que hizo la IA. «Quiero algo nuevo» no se guarda.
  static const Set<String> moods = {
    'Con energía', 'Melancólico', 'Para concentrarme', 'De carretera',
    'Para bailar', 'Para entrenar',
  };

  String get _moodKey => modeKey('assistant_mood_cache_v1');

  static String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  @override
  Future<AssistantResult?> moodToday(String mood) async {
    if (!moods.contains(mood)) return null;
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_moodKey);
      if (raw == null) return null;
      final all = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final e = all[mood];
      if (e is! Map || e['day'] != _today()) return null;
      return ChatMsg.fromJson({'u': false, 't': '', 'r': e['r']}).result;
    } catch (e) {
      AppLog.w('asistente', e);
      return null;
    }
  }

  @override
  Future<void> keepMood(String mood, AssistantResult r) async {
    if (!moods.contains(mood) ||
        r.source == 'Reglas simples' ||
        r.songs.isEmpty) {
      return;
    }
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_moodKey);
      final today = _today();
      final all = raw == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      // Solo las de hoy: las de días anteriores ya no sirven.
      all.removeWhere((_, v) => v is! Map || v['day'] != today);
      all[mood] = {'day': today, 'r': ChatMsg(false, '', r).toJson()['r']};
      await sp.setString(_moodKey, jsonEncode(all));
    } catch (e) {
      AppLog.w('asistente', e);
    }
  }

  final DeezerService _dz = DeezerService();

  @override
  Future<String> coverFor(String artist, String title) =>
      _dz.coverForTrack(artist, title);

  @override
  Future<String> savePlaylist(AssistantResult r) async {
    final p = await PlaylistService.instance.create(r.title);
    await PlaylistService.instance.addMany(p.id, r.songs);
    PlaybackUi.instance.bumpLibrary();
    return p.name;
  }

  @override
  Future<void> loadAiSettings() => AiSettings.instance.load();

  @override
  bool get noKeys {
    final s = AiSettings.instance;
    return s.groqKey.trim().isEmpty && s.geminiKey.trim().isEmpty;
  }

  @override
  bool get fromFriend => AiSettings.instance.fromFriend;

  @override
  int get maxSongs => AiSettings.instance.maxSongs;

  @override
  bool get generalMode => MusicModeService.general;

  @override
  String get guideName => MusicModeService.profile.guideName;

  @override
  String byMode(String rock, String general) =>
      MusicModeService.general ? general : rock;
}

final assistantRepositoryProvider =
    Provider<AssistantRepository>((ref) => AppAssistantRepository());
