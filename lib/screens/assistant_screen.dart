import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/undo.dart';
import '../widgets/section_header.dart';

import '../models/song.dart';
import '../services/ai_client.dart';
import '../services/ai_settings.dart';
import '../services/assistant_service.dart';
import '../services/deezer_service.dart';
import '../widgets/cover_art.dart';
import '../services/playlist_service.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';
import '../widgets/player_route.dart';
import '../services/playback_ui.dart';
import 'ai_settings_screen.dart';
import 'song_list_screen.dart';
import '../services/prefs.dart';
import '../widgets/voice_input.dart';
import '../services/app_log.dart';
import '../core/format.dart';
import '../core/app_navigator.dart';

part 'assistant/assistant_widgets.dart';

class _Msg {
  final bool fromUser;
  final String text;
  final AssistantResult? result;
  _Msg(this.fromUser, this.text, [this.result]);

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

  static _Msg fromJson(Map<String, dynamic> j) {
    final r = j['r'] as Map<String, dynamic>?;
    return _Msg(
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

/// Listas de los botones de ánimo, guardadas por día (una por modo): tocar
/// el mismo ánimo el mismo día no vuelve a gastar cuota de IA. Solo se
/// guardan las que hizo la IA; las de reglas simples no.
class _MoodCache {
  /// «Quiero algo nuevo» no se guarda: pide novedades cada vez.
  static const Set<String> moods = {
    'Con energía', 'Melancólico', 'Para concentrarme', 'De carretera',
    'Para bailar', 'Para entrenar',
  };

  static String get _key => modeKey('assistant_mood_cache_v1');

  static String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  static Future<AssistantResult?> get(String mood) async {
    if (!moods.contains(mood)) return null;
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_key);
      if (raw == null) return null;
      final all = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final e = all[mood];
      if (e is! Map || e['day'] != _today()) return null;
      return _Msg.fromJson({'u': false, 't': '', 'r': e['r']}).result;
    } catch (e) {
      AppLog.w('assistant_screen', e);
      return null;
    }
  }

  static Future<void> put(String mood, AssistantResult r) async {
    if (!moods.contains(mood) ||
        r.source == 'Reglas simples' ||
        r.songs.isEmpty) {
      return;
    }
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_key);
      final today = _today();
      final all = raw == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      // Solo las de hoy: las de días anteriores ya no sirven.
      all.removeWhere((_, v) => v is! Map || v['day'] != today);
      all[mood] = {'day': today, 'r': _Msg(false, '', r).toJson()['r']};
      await sp.setString(_key, jsonEncode(all));
    } catch (e) {
      AppLog.w('assistant_screen', e);
    }
  }
}

/// La conversación se guarda (una por modo): sobrevive a cerrar la app y a
/// cambiar de estilo o de modo.
class _ChatStore {
  static String get _key => modeKey('assistant_chat_v1');

  static Future<List<_Msg>> load() async {
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_key);
      if (raw == null) return [];
      return [
        for (final e in jsonDecode(raw) as List)
          _Msg.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<_Msg> l) async {
    try {
      final sp = await Prefs.get();
      // Las últimas 20 entradas.
      final keep = l.length > 20 ? l.sublist(l.length - 20) : l;
      await sp.setString(
          _key, jsonEncode([for (final m in keep) m.toJson()]));
    } catch (e) { AppLog.w('assistant_screen', e); }
  }
}


/// Chat con el asistente: pide listas por ánimo o con tus propias palabras.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  /// setState para los métodos que viven en las extensiones (part).
  void _rebuild(VoidCallback fn) => setState(fn);

  static List<String> get _tweaks => [
    'Más tranquilo',
    byMode('Más pesado', 'Más movido'),
    'Solo en español',
    'Más canciones nuevas',
  ];

  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<_Msg> _msgs = [];
  bool _busy = false;
  /// Turno de la petición en curso: «Detener» lo cambia y la respuesta
  /// que llegue tarde se descarta.
  int _turn = 0;

  void _stop() {
    if (!_busy) return;
    _turn++;
    setState(() {
      _busy = false;
      _msgs.add(_Msg(false, 'Listo, lo detuve. Pídeme otra cosa cuando quieras.'));
    });
    _persist();
  }
  bool _noKeys = false;

  void _wantPrompt() {
    final p = AppNavigator.assistantPrompt.value;
    if (p == null || p.isEmpty) return;
    AppNavigator.assistantPrompt.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _send(p);
    });
  }

  @override
  void initState() {
    super.initState();
    AppNavigator.assistantPrompt.addListener(_wantPrompt);
    // La pestaña se construye al abrirla: atiende lo que se pidió antes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wantPrompt();
    });
    _ChatStore.load().then((l) {
      if (!mounted || l.isEmpty || _msgs.isNotEmpty) return;
      setState(() => _msgs.addAll(l));
      _toBottom();
      // Al volver, completar las portadas que faltaran en la última lista.
      for (final m in _msgs.reversed) {
        if (m.result != null) {
          _loadCovers(m.result!);
          break;
        }
      }
    });
    AiSettings.instance.load().then((_) {
      final s = AiSettings.instance;
      if (mounted) {
        setState(() =>
            _noKeys = s.groqKey.trim().isEmpty && s.geminiKey.trim().isEmpty);
      }
    });
  }

  @override
  void dispose() {
    AppNavigator.assistantPrompt.removeListener(_wantPrompt);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  /// Listas repetidas del día (salieron de [_MoodCache]): muestran «Otra
  /// lista». Clave: la lista; valor: el ánimo.
  final Map<AssistantResult, String> _reused = {};

  Future<void> _send(String text, {bool fresh = false}) async {
    final t = text.trim();
    if (t.isEmpty || _busy) return;
    // Mismo ánimo el mismo día: la lista de antes, al instante y sin IA.
    if (!fresh) {
      final cached = await _MoodCache.get(t);
      if (!mounted) return;
      if (cached != null && !_busy) {
        FocusScope.of(context).unfocus();
        setState(() {
          _msgs.add(_Msg(true, t));
          _msgs.add(_Msg(false, cached.reply, cached));
          _reused[cached] = t;
          _input.clear();
        });
        _persist();
        _toBottom();
        unawaited(_loadCovers(cached));
        return;
      }
    }
    FocusScope.of(context).unfocus();
    final history = [
      for (final m in _msgs)
        AiMessage(m.fromUser, m.fromUser ? m.text : _summary(m)),
    ];
    setState(() {
      _msgs.add(_Msg(true, t));
      _busy = true;
      _input.clear();
    });
    _toBottom();
    final turn = ++_turn;
    AssistantResult r;
    try {
      r = await AssistantService.instance.ask(t, history);
    } catch (_) {
      r = const AssistantResult(
          'No pude armar la lista ahora. Revisa tu conexión e inténtalo de nuevo.',
          '',
          <Song>[],
          'Reglas simples');
    }
    if (!mounted || turn != _turn) return;
    setState(() {
      _msgs.add(_Msg(false, r.reply, r));
      _busy = false;
    });
    _persist();
    _toBottom();
    // Doble toque suave: la lista está lista.
    if (r.songs.isNotEmpty) {
      unawaited(HapticFeedback.lightImpact());
      Future<void>.delayed(
          const Duration(milliseconds: 120), HapticFeedback.lightImpact);
    }
    unawaited(_loadCovers(r));
    unawaited(_MoodCache.put(t, r));
    _retryLater(t, history, r);
    // Si la IA trajo bastante menos del máximo, pide un lote más.
    final mx = AiSettings.instance.maxSongs;
    if ((r.source == 'Gemini' || r.source == 'Groq') &&
        r.songs.length >= 3 &&
        mx >= 60 &&
        r.songs.length < mx * 0.8) {
      await _expand(r);
    }
  }

  void _persist() => _ChatStore.save(_msgs);

  /// Si la lista salió con reglas por un límite POR MINUTO de la IA, se
  /// vuelve a pedir sola una vez a los 60 s y, si ahora responde la IA, la
  /// lista con reglas se reemplaza por la nueva. No pasa si mientras tanto
  /// escribiste otra cosa o saliste de la pantalla.
  void _retryLater(String text, List<AiMessage> history, AssistantResult r) {
    if (r.source != 'Reglas simples' ||
        AiFailure.limitIn(r.note) != AiLimit.minute) {
      return;
    }
    final turn = _turn;
    Future<void>.delayed(const Duration(seconds: 60), () async {
      if (!mounted || turn != _turn || _busy) return;
      final i = _msgs.indexWhere((m) => identical(m.result, r));
      if (i < 0) return;
      AssistantResult again;
      try {
        again = await AssistantService.instance.ask(text, history);
      } catch (e) {
        AppLog.w('asistente', e);
        return;
      }
      if (!mounted || turn != _turn || again.source == 'Reglas simples') return;
      final j = _msgs.indexWhere((m) => identical(m.result, r));
      if (j < 0) return;
      setState(() => _msgs[j] = _Msg(false, again.reply, again));
      _persist();
      unawaited(_MoodCache.put(text, again));
      unawaited(_loadCovers(again));
    });
  }

  final Set<AssistantResult> _covering = {};

  /// Busca las portadas reales de toda la lista, una por una (Deezer limita
  /// el ritmo de peticiones).
  Future<void> _loadCovers(AssistantResult r) async {
    if (!_covering.add(r)) return;
    final dz = DeezerService();
    try {
      for (var i = 0; i < r.songs.length; i++) {
        if (!mounted) return;
        final s = r.songs[i];
        if (s.image.isNotEmpty) continue;
        try {
          final c = await dz.coverForTrack(s.artist, s.title);
          if (c.isNotEmpty) {
            r.songs[i] = Song(
              title: s.title,
              artist: s.artist,
              album: s.album,
              image: c,
              url: s.url,
              videoId: s.videoId,
              query: s.query,
            );
            if (mounted && (i < 8 || i % 5 == 0)) setState(() {});
          }
        } catch (e) { AppLog.w('assistant_screen', e); }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      if (mounted) setState(() {});
      // Las portadas también quedan guardadas en la conversación.
      _persist();
    } finally {
      _covering.remove(r);
    }
  }

  /// Resumen de la respuesta anterior para que la IA tenga contexto.
  String _summary(_Msg m) {
    final r = m.result;
    if (r == null || r.songs.isEmpty) return m.text;
    final names = r.songs.take(10).map((s) => '${s.artist} - ${s.title}');
    return '${m.text} Lista "${r.title}": ${names.join('; ')}';
  }

  Future<void> _save(AssistantResult r) async {
    final p = await PlaylistService.instance.create(r.title);
    await PlaylistService.instance.addMany(p.id, r.songs);
    PlaybackUi.instance.bumpLibrary();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('Guardada como "${p.name}" en Mi música.')));
  }

  void _close(_Msg m) {
    final i = _msgs.indexOf(m);
    if (i < 0) return;
    _Msg? q;
    setState(() {
      _msgs.removeAt(i);
      if (i - 1 >= 0 && _msgs[i - 1].fromUser) q = _msgs.removeAt(i - 1);
    });
    _persist();
    final at = q != null ? i - 1 : i;
    final mm = ScaffoldMessenger.of(context);
    mm.clearSnackBars();
    mm.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      persist: false,
      content: const Text('Lista descartada'),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () {
          if (!mounted) return;
          setState(() {
            final pos = at.clamp(0, _msgs.length);
            if (q != null) {
              _msgs.insert(pos, q!);
              _msgs.insert(pos + 1, m);
            } else {
              _msgs.insert(pos, m);
            }
          });
          _persist();
        },
      ),
    ));
  }

  bool _expanding = false;

  Future<void> _expand(AssistantResult cur) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _expanding = true;
    });
    _toBottom();
    try {
      final mx = AiSettings.instance.maxSongs;
      final room = mx - cur.songs.length;
      if (room <= 0) {
        if (mounted) {
          setState(() {
            _busy = false;
            _expanding = false;
          });
        }
        return;
      }
      final r = await AssistantService.instance.ask(
          'Amplía la lista "${cur.title}" con ${room > 50 ? 50 : room} canciones más, distintas a las '
              'que ya tienes: ${cur.songs.take(40).map((s) => '${s.artist} - ${s.title}').join('; ')}',
          const <AiMessage>[]);
      final seen = {
        for (final s in cur.songs) '${s.artist}|${s.title}'.toLowerCase()
      };
      var added = 0;
      for (final s in r.songs) {
        if (cur.songs.length >= mx) break;
        if (seen.add('${s.artist}|${s.title}'.toLowerCase())) {
          cur.songs.add(s);
          added++;
        }
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _expanding = false;
      });
      // Lo que agrega «Ampliar» también se guarda.
      _persist();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(added > 0
              ? 'Se agregaron $added canciones (${thousands(cur.songs.length)} en total).'
              : 'No encontré más canciones nuevas.')));
      unawaited(_loadCovers(cur));
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _expanding = false;
        });
      }
    }
  }


  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const AiSettingsScreen()));
    final s = AiSettings.instance;
    if (mounted) {
      setState(() =>
          _noKeys = s.groqKey.trim().isEmpty && s.geminiKey.trim().isEmpty);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ReadingScale(child: Builder(builder: _body));

  Widget _body(BuildContext context) {
    return Scaffold(
      backgroundColor: context.look.glass ? Colors.transparent : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
              child: Row(children: [
                _avatar(36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(context.look.title('Asistente'),
                            style: context.type.oswald(20)),
                      ),
                      Text(MusicModeService.profile.guideName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: context.palette.textDim, fontSize: AppType.caption)),
                    ],
                  ),
                ),
                // Ajustes de la IA siempre a mano; punto ámbar si falta la clave.
                IconButton(
                  tooltip: _noKeys
                      ? 'Ajustes de la IA (falta la clave)'
                      : 'Ajustes de la IA',
                  onPressed: _openSettings,
                  icon: Stack(clipBehavior: Clip.none, children: [
                    // Llave: el engranaje queda solo para «Ajustes» generales.
                    const Icon(Icons.key_rounded),
                    if (_noKeys)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: context.palette.amber),
                        ),
                      ),
                  ]),
                ),
                if (_msgs.isNotEmpty)
                  IconButton(
                    tooltip: 'Limpiar conversación',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: _clearChat,
                  ),
              ]),
            ),
            Expanded(
              // Desvanecido abajo: lo que sigue se ve como «hay más», no
              // como botones cortados contra el campo de texto.
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, 0.94, 1],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_msgs.isEmpty) _welcome(),
                  for (var i = 0; i < _msgs.length; i++)
                    // La última respuesta se anuncia sola con TalkBack.
                    Semantics(
                      liveRegion: i == _msgs.length - 1 && !_msgs[i].fromUser,
                      child: _bubble(_msgs[i], i == _msgs.length - 1 && !_busy),
                    ),
                  if (_busy)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(children: [
                        _avatar(32),
                        const SizedBox(width: 10),
                        const _TypingDots(),
                        const SizedBox(width: 10),
                        Expanded(
                          // Si ya hay lista y solo se suman más, se dice.
                          child: Text(
                              _expanding
                                  ? 'Sumando más canciones a tu lista…'
                                  : 'Armando tu lista…',
                              style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: context.palette.textFaint)),
                        ),
                        TextButton.icon(
                          onPressed: _stop,
                          icon: const Icon(Icons.stop_rounded, size: 18),
                          label: const Text('Detener'),
                        ),
                      ]),
                    )),
                ],
              ),
              ),
            ),
            if (_noKeys)
              Material(
                color: context.palette.surface,
                child: InkWell(
                  onTap: _openSettings,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                        border: Border(
                            top: BorderSide(color: context.palette.outline))),
                    child: Row(children: [
                      Text('Funciona sin IA. ',
                          style: TextStyle(
                              fontSize: AppType.label,
                              color: context.palette.textDim)),
                      Text('Activar IA gratis ›',
                          style: TextStyle(
                              fontSize: AppType.label,
                              fontWeight: FontWeight.w700,
                              color: context.palette.redText)),
                    ]),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: InputDecoration(
                      hintText: 'Pide una lista…',
                      // Micrófono: pedirla hablando (se envía sola).
                      suffixIcon: _input.text.isEmpty
                          ? IconButton(
                              tooltip: 'Pedir por voz',
                              icon: Icon(Icons.mic_rounded,
                                  color: context.palette.amber),
                              onPressed: () async {
                                final t = await listenVoice(context,
                                    hint: byMode('Ej: rock en español de los 90', 'Ej: salsa de los 90'));
                                if (t != null && mounted) unawaited(_send(t));
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: context.palette.surfaceHigh,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: context.palette.outline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: context.palette.outline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: context.palette.red),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: Builder(builder: (context) {
                    final empty = _input.text.trim().isEmpty;
                    return Ink(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: empty ? context.palette.surfaceHigh : context.palette.redBtn),
                      child: Semantics(
                        button: true,
                        enabled: !empty,
                        label: 'Enviar',
                        child: InkWell(
                          onTap: _busy || empty ? null : () => _send(_input.text),
                          child: Tooltip(
                            message: 'Enviar',
                            child: Icon(Icons.arrow_forward_rounded,
                                color: empty ? context.palette.textFaint : Colors.white),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}


/// Tres puntos que laten mientras el asistente piensa.
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: context.palette.outline),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Opacity(
                opacity: reduced
                    ? 0.8
                    : 0.3 +
                        0.7 *
                            (0.5 +
                                0.5 *
                                    math.sin(2 * math.pi * (_c.value - i * 0.18))),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: context.palette.textDim),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
