import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/song.dart';
import 'app_log.dart';
import 'playback_ui.dart';
import 'prefs.dart';

/// Lo que está sonando (o sonó hace poco) en el teléfono de un amigo.
class BandNow {
  final String name;
  final Song song;
  final DateTime at;
  const BandNow(this.name, this.song, this.at);
}

/// «Qué suena en la banda»: tu grupo de amigos ve qué está escuchando cada
/// uno. Sin cuentas: el grupo es un canal secreto de ntfy.sh (un servicio
/// gratuito de avisos) cuyo nombre solo conoce quien recibe el código
/// «rpb1.…». Solo se manda tu nombre, el artista, la canción y el id del
/// video, cuando llevas 20 s con la misma canción. Se apaga con un toque.
class BandFeed {
  BandFeed._();
  static final BandFeed instance = BandFeed._();

  static const String prefix = 'rpb1.';
  static const String _kTopic = 'band_topic_v1';
  static const String _kName = 'band_name_v1';
  static const String _kOn = 'band_on_v1';
  static const String host = 'https://ntfy.sh';

  final ValueNotifier<String?> topic = ValueNotifier<String?>(null);
  final ValueNotifier<bool> on = ValueNotifier<bool>(true);
  String myName = '';
  bool _started = false;
  Timer? _debounce;
  String _lastSent = '';

  Future<void> load() async {
    final sp = await Prefs.get();
    topic.value = sp.getString(_kTopic);
    myName = sp.getString(_kName) ?? '';
    on.value = sp.getBool(_kOn) ?? true;
  }

  /// Empieza a escuchar los cambios de canción (una sola vez).
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await load();
    PlaybackUi.instance.song.addListener(_onSong);
  }

  void _onSong() {
    _debounce?.cancel();
    final s = PlaybackUi.instance.song.value;
    if (s == null || topic.value == null || !on.value) return;
    _debounce = Timer(const Duration(seconds: 20), () {
      final now = PlaybackUi.instance.song.value;
      if (now == null || now.matchKey != s.matchKey) return;
      if (!PlaybackUi.instance.playing.value) return;
      unawaited(publish(now));
    });
  }

  static String newTopic() {
    const abc = 'abcdefghijkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return 'rockplay-${List.generate(24, (_) => abc[r.nextInt(abc.length)]).join()}';
  }

  static String codeFor(String topic) => '$prefix$topic';

  static String? find(String text) =>
      RegExp(r'rpb1\.(rockplay-[a-z0-9]{24})').firstMatch(text)?.group(0);

  static String? topicOf(String code) =>
      RegExp(r'^rpb1\.(rockplay-[a-z0-9]{24})$').firstMatch(code.trim())?.group(1);

  Future<String> create(String name) async {
    final t = newTopic();
    await join(codeFor(t), name);
    return t;
  }

  Future<bool> join(String code, String name) async {
    final t = topicOf(code);
    if (t == null) return false;
    final sp = await Prefs.get();
    await sp.setString(_kTopic, t);
    await setName(name);
    topic.value = t;
    return true;
  }

  Future<void> setName(String name) async {
    myName = name.trim().isEmpty ? 'Alguien' : name.trim();
    final sp = await Prefs.get();
    await sp.setString(_kName, myName);
  }

  Future<void> setOn(bool v) async {
    on.value = v;
    final sp = await Prefs.get();
    await sp.setBool(_kOn, v);
  }

  Future<void> leave() async {
    final sp = await Prefs.get();
    await sp.remove(_kTopic);
    topic.value = null;
  }

  Future<void> publish(Song s) async {
    final t = topic.value;
    if (t == null || !on.value) return;
    final key = s.matchKey;
    if (key == _lastSent) return;
    _lastSent = key;
    try {
      await http
          .post(Uri.parse('$host/$t'),
              body: jsonEncode({
                'n': myName,
                'a': s.artist,
                't': s.title,
                'v': s.videoId,
              }))
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      AppLog.w('banda', e);
    }
  }

  /// Lo último de cada amigo en las 6 horas pasadas (el más reciente
  /// primero), sin ti.
  Future<List<BandNow>> fetch() async {
    final t = topic.value;
    if (t == null) return const [];
    final r = await http
        .get(Uri.parse('$host/$t/json?poll=1&since=6h'))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) throw Exception('ntfy ${r.statusCode}');
    return parse(r.body, me: myName);
  }

  /// Aparte para probarlo sin red: una línea JSON por aviso.
  static List<BandNow> parse(String body, {String me = ''}) {
    final last = <String, BandNow>{};
    for (final line in const LineSplitter().convert(body)) {
      if (line.trim().isEmpty) continue;
      try {
        final e = jsonDecode(line);
        if (e is! Map || e['event'] != 'message') continue;
        final m = jsonDecode('${e['message']}');
        if (m is! Map) continue;
        final name = '${m['n'] ?? ''}'.trim();
        final title = '${m['t'] ?? ''}'.trim();
        if (name.isEmpty || title.isEmpty || name == me) continue;
        final v = '${m['v'] ?? ''}';
        final at = DateTime.fromMillisecondsSinceEpoch(
            ((e['time'] as num?) ?? 0).toInt() * 1000);
        final artist = '${m['a'] ?? ''}'.trim();
        final n = BandNow(
            name.length > 40 ? name.substring(0, 40) : name,
            Song(
              title: title.length > 150 ? title.substring(0, 150) : title,
              artist: artist.length > 150 ? artist.substring(0, 150) : artist,
              videoId: RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(v) ? v : '',
              query: '$artist $title'.trim(),
            ),
            at);
        final prev = last[name];
        if (prev == null || prev.at.isBefore(at)) last[name] = n;
      } catch (_) {}
    }
    return last.values.toList()..sort((a, b) => b.at.compareTo(a.at));
  }
}
