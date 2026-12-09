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
import '../widgets/playback_ui.dart';
import 'ai_settings_screen.dart';
import 'song_list_screen.dart';
import '../services/prefs.dart';
import 'offline_screen.dart';
import '../widgets/voice_input.dart';
import '../services/app_log.dart';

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

/// Pide al asistente algo desde fuera (ej. la tarjeta de Inicio).
final ValueNotifier<String?> assistantWantPrompt = ValueNotifier<String?>(null);

/// Chat con el asistente: pide listas por ánimo o con tus propias palabras.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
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
    final p = assistantWantPrompt.value;
    if (p == null || p.isEmpty) return;
    assistantWantPrompt.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _send(p);
    });
  }

  @override
  void initState() {
    super.initState();
    assistantWantPrompt.addListener(_wantPrompt);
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
    assistantWantPrompt.removeListener(_wantPrompt);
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

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _busy) return;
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

  Future<void> _expand(AssistantResult cur) async {
    if (_busy) return;
    setState(() => _busy = true);
    _toBottom();
    try {
      final mx = AiSettings.instance.maxSongs;
      final room = mx - cur.songs.length;
      if (room <= 0) {
        if (mounted) setState(() => _busy = false);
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
      setState(() => _busy = false);
      // Lo que agrega «Ampliar» también se guarda.
      _persist();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(added > 0
              ? 'Se agregaron $added canciones (${thousands(cur.songs.length)} en total).'
              : 'No encontré más canciones nuevas.')));
      unawaited(_loadCovers(cur));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _chip(String label, VoidCallback onTap) => Material(
        color: AppColors.surfaceHigh,
        shape: StadiumBorder(side: BorderSide(color: AppColors.outline)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: _busy ? null : onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: AppType.bodySm, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      );

  /// Aviso claro cuando la IA no respondió (cuota gratis agotada o error)
  /// y la lista salió con reglas simples.
  Widget _quotaBanner(String detail) {
    final quota = detail.contains('límite');
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.sm),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.amberTint,
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
        border: Border.all(color: AppColors.amberLine),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded,
            color: AppColors.amber, size: 20),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
            quota
                ? (AiSettings.instance.fromFriend
                    ? 'Se acabó la cuota gratis de la clave que te compartieron (la usan varios teléfonos), así que usé reglas simples. Saca tu propia clave gratis de Gemini en Ajustes › Inteligencia artificial: toma 2 minutos.'
                    : 'Se acabó tu cuota gratis de IA por hoy, así que usé reglas simples. Mañana vuelve a pensar con IA.')
                : 'La IA no respondió esta vez, así que usé reglas simples. Prueba de nuevo en un rato.',
            style: TextStyle(
                fontSize: AppType.label,
                height: 1.35,
                color: AppColors.amber),
          ),
        ),
      ]),
    );
  }


  Widget _infoBanner(String text) => Container(
        margin: const EdgeInsets.only(top: AppSpace.sm),
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: AppColors.amberTint,
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
          border: Border.all(color: AppColors.amberLine),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline_rounded,
              color: AppColors.amber, size: 20),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: AppType.label,
                    height: 1.35,
                    color: AppColors.amber)),
          ),
        ]),
      );

  void _clearChat() {
    final old = List<_Msg>.of(_msgs);
    setState(() => _msgs.clear());
    _persist();
    showUndo(context, 'Conversación borrada', () {
      if (mounted) setState(() => _msgs..clear()..addAll(old));
      _persist();
    });
  }

  Widget _avatar(double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle, gradient: AppColors.accent),
        child: Icon(Icons.auto_awesome_rounded,
            color: Colors.white, size: size * 0.5),
      );

  Widget _bubble(_Msg m, bool last) {
    final r = m.result;
    final user = m.fromUser;
    final box = Container(
      constraints: const BoxConstraints(maxWidth: 300),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        // Rojo sólido (≥4,5:1 con texto blanco), sin degradado.
        color: user ? AppColors.redBtn : AppColors.surface,
        border: user ? null : Border.all(color: AppColors.outline),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppLook.r(AppRadius.lg)),
          topRight: Radius.circular(AppLook.r(AppRadius.lg)),
          bottomLeft: Radius.circular(user ? AppLook.r(AppRadius.lg) : AppRadius.xs),
          bottomRight: Radius.circular(user ? AppRadius.xs : AppLook.r(AppRadius.lg)),
        ),
      ),
      child: Text(m.text,
          style: TextStyle(
              fontSize: AppType.body,
              height: 1.45,
              color: user ? Colors.white : AppColors.text)),
    );
    if (user) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Align(alignment: Alignment.centerRight, child: box),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _avatar(32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(alignment: Alignment.centerLeft, child: box),
                if (r != null && r.songs.isNotEmpty) _playlistCard(r, () => _close(m)),
                // Por qué eligió cada canción (transparencia del asistente).
                if (r != null && r.why.isNotEmpty) _whyList(r),
                if (r != null && r.source == 'Reglas simples' && !_noKeys)
                  _quotaBanner(r.note ?? ''),
                // Si la lista salió con IA (aunque fuera con el segundo
                // servicio), no se habla de servicios: solo lo que le
                // importa al usuario (p. ej. lanzamientos no consultados).
                if (r != null && r.note != null && r.source != 'Reglas simples' &&
                    r.note!.toLowerCase().contains('lanzamiento'))
                  _infoBanner('No pude consultar los lanzamientos ahora.'),
                if (r != null && last && r.songs.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Dense(
                      max: 1.15,
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        _chip('Ampliar a ${AiSettings.instance.maxSongs}', () => _expand(r)),
                        for (final t in _tweaks) _chip(t, () => _send(t)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static List<List<Color>> get _grads => AppPalettes.cards;

  BoxDecoration _grad(int i) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _grads[i % _grads.length],
        ),
      );

  Widget _whyList(AssistantResult r) {
    final rows = [
      for (final s in r.songs)
        if (r.why[AssistantResult.whyKey(s)] != null)
          (s, r.why[AssistantResult.whyKey(s)]!)
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Por qué elegí estas canciones',
            style: TextStyle(
                fontSize: AppType.label,
                fontWeight: FontWeight.w700,
                color: AppColors.textDim)),
        children: [
          for (final e in rows.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${e.$1.artist} – ${e.$1.title}: ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                      text: e.$2, style: TextStyle(color: AppColors.textDim)),
                ])),
              ),
            ),
          if (rows.length > 20)
            Align(
              alignment: Alignment.centerLeft,
              child: Text('…y ${rows.length - 20} más.',
                  style: TextStyle(color: AppColors.textFaint)),
            ),
        ],
      ),
    );
  }

  Widget _mosaic(double size, List<Song> songs) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
      child: SizedBox(
        width: size,
        height: size,
        child: Column(children: [
          for (var r = 0; r < 2; r++)
            Expanded(
              child: Row(children: [
                for (var c = 0; c < 2; c++)
                  Expanded(
                    child: Container(
                        margin: EdgeInsets.only(
                            right: c == 0 ? 1 : 0, bottom: r == 0 ? 1 : 0),
                        decoration: _grad(r * 2 + c),
                        child: (r * 2 + c) < songs.length &&
                                songs[r * 2 + c].image.isNotEmpty
                            ? CoverArt(
                                url: songs[r * 2 + c].image,
                                radius: 0,
                                seed: songs[r * 2 + c].artist)
                            : null),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _playlistCard(AssistantResult r, VoidCallback onClose) {
    // Letra a máx. 1,2×: con la escala 2× del chat el título se partía a
    // mitad de palabra («Descubrimie/nto»).
    return Dense(child: _playlistCardBody(r, onClose));
  }

  Widget _playlistCardBody(AssistantResult r, VoidCallback onClose) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.outline),
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _mosaic(56, r.songs),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text('${thousands(r.songs.length)} canciones',
                      style: TextStyle(
                          color: AppColors.textDim, fontSize: AppType.caption)),
                  const SizedBox(height: 6),
                  // «Hecha con IA» / «Hecha sin IA»; al tocarla dice cuál.
                  Builder(builder: (context) {
                    final ai = r.source == 'Gemini' || r.source == 'Groq';
                    return InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      onTap: () => ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                            content: Text(ai
                                ? 'Usé ${r.source}.'
                                : 'La IA no respondió; usé reglas simples.'))),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          border: Border.all(
                              color: ai ? AppColors.amberLine : AppColors.outline),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (ai) ...[
                            Icon(Icons.auto_awesome_rounded,
                                size: 13, color: AppColors.amber),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(ai ? 'Hecha con IA' : 'Hecha sin IA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: AppType.caption,
                                    fontWeight: FontWeight.w700,
                                    color: ai
                                        ? AppColors.amber
                                        : AppColors.textDim)),
                          ),
                        ]),
                      ),
                    );
                  }),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cerrar lista',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: Icon(Icons.close_rounded,
                  color: AppColors.textDim, size: 22),
            ),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < r.songs.length && i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(
                  width: 40,
                  height: 40,
                  child: CoverArt(
                      url: r.songs[i].image,
                      radius: AppRadius.sm,
                      seed: r.songs[i].artist),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.songs[i].title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: AppType.bodySm)),
                        Text(r.songs[i].artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: AppColors.textDim, fontSize: AppType.caption)),
                      ]),
                ),
              ]),
            ),
          if (r.songs.length > 3)
            InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SongListScreen(
                        title: r.title,
                        subtitle: '${thousands(r.songs.length)} canciones',
                        songs: r.songs,
                        emptyMessage: 'Lista vacía.',
                      ))),
              child: Container(
                height: 48,
                alignment: Alignment.centerLeft,
                child: Text('Ver las ${r.songs.length - 3} restantes',
                    style: TextStyle(
                        color: AppColors.amber,
                        fontSize: AppType.label,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 8),
          // Principal arriba a lo ancho; secundarios en dos columnas: con
          // letra grande nada queda cortado.
          Dense(
            max: 1.15,
            child: Column(children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.redBtn,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: const StadiumBorder()),
                  onPressed: () => playSongs(context, r.songs, 0, source: 'Asistente'),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Reproducir'),
                ),
              ),
              const SizedBox(height: 8),
              // Con letra grande no caben juntos: van uno debajo del otro.
              Builder(builder: (context) {
                final shuffleBtn = OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        side: BorderSide(color: AppColors.outline),
                        shape: const StadiumBorder()),
                    onPressed: () {
                      final mix = List<Song>.of(r.songs)..shuffle();
                      playSongs(context, mix, 0, source: 'Asistente');
                    },
                    icon: const Icon(Icons.shuffle_rounded, size: 20),
                    label: const Text('Aleatorio',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  );
                final saveBtn = OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        side: BorderSide(color: AppColors.outline),
                        shape: const StadiumBorder()),
                    onPressed: () => _save(r),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Guardar',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  );
                if (MediaQuery.textScalerOf(context).scale(10) > 13) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [shuffleBtn, const SizedBox(height: 8), saveBtn],
                  );
                }
                return Row(children: [
                  Expanded(child: shuffleBtn),
                  const SizedBox(width: 8),
                  Expanded(child: saveBtn),
                ]);
              }),
            ]),
          ),
        ],
      ),
    );
  }

  static List<List<Object>> get _moodTiles => [
    ['Con energía', AppPalettes.fire],
    ['Melancólico', AppPalettes.graphite],
    ['Para concentrarme', AppPalettes.steel],
    ['De carretera', AppPalettes.rust],
    ['Quiero algo nuevo', AppPalettes.amber],
    MusicModeService.general
        ? ['Para bailar', AppPalettes.burgundy]
        : ['Para entrenar', AppPalettes.burgundy],
  ];

  Widget _moodTile(List<Object> t) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: t[1] as List<Color>,
          ),
        ),
        child: InkWell(
          onTap: _busy ? null : () => _send(t[0] as String),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(t[0] as String,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: AppType.body, height: 1.1)),
          ),
        ),
      ),
    );
  }

  Widget _welcome() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(AppLook.r(AppRadius.xl)),
            border: Border.all(color: AppColors.borderAccent),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('¿QUÉ SUENA HOY?', style: AppType.overlineOnAccent),
              const SizedBox(height: 6),
              Text(AppLook.title('Cuéntame cómo estás\ny armo tu lista'),
                  style: AppType.oswald(20, height: 1.15)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('Elige un ánimo',
            padding: EdgeInsets.fromLTRB(0, 0, 0, 10)),
        Dense(child: GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          // Alto según la letra (con letra grande la casilla crece).
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: rowHeight(context, 64),
          ),
          children: [for (final t in _moodTiles) _moodTile(t)],
        )),
      ],
    );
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
      backgroundColor: AppLook.glass ? Colors.transparent : null,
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
                        child: Text(AppLook.title('Asistente'),
                            style: AppType.oswald(20)),
                      ),
                      Text(MusicModeService.profile.guideName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.textDim, fontSize: AppType.caption)),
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
                              shape: BoxShape.circle, color: AppColors.amber),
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
                          child: Text('Armando tu lista…',
                              style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: AppColors.textFaint)),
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
                color: AppColors.surface,
                child: InkWell(
                  onTap: _openSettings,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                        border: Border(
                            top: BorderSide(color: AppColors.outline))),
                    child: Row(children: [
                      Text('Funciona sin IA. ',
                          style: TextStyle(
                              fontSize: AppType.label,
                              color: AppColors.textDim)),
                      Text('Activar IA gratis ›',
                          style: TextStyle(
                              fontSize: AppType.label,
                              fontWeight: FontWeight.w700,
                              color: AppColors.redText)),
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
                                  color: AppColors.amber),
                              onPressed: () async {
                                final t = await listenVoice(context,
                                    hint: byMode('Ej: rock en español de los 90', 'Ej: salsa de los 90'));
                                if (t != null && mounted) unawaited(_send(t));
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: AppColors.surfaceHigh,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: AppColors.outline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: AppColors.outline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: AppColors.red),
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
                          color: empty ? AppColors.surfaceHigh : AppColors.redBtn),
                      child: Semantics(
                        button: true,
                        enabled: !empty,
                        label: 'Enviar',
                        child: InkWell(
                          onTap: _busy || empty ? null : () => _send(_input.text),
                          child: Tooltip(
                            message: 'Enviar',
                            child: Icon(Icons.arrow_forward_rounded,
                                color: empty ? AppColors.textFaint : Colors.white),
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
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
        border: Border.all(color: AppColors.outline),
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
                      shape: BoxShape.circle, color: AppColors.textDim),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
