import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/song.dart';
import '../services/ai_client.dart';
import '../services/ai_json.dart';
import '../services/embed_bridge.dart';
import '../services/playback_service.dart';
import '../services/prefs.dart';
import '../theme/app_theme.dart';
import '../services/app_log.dart';

/// «Modo ensayo» (pestaña Tocar del reproductor): tonalidad, BPM,
/// afinación y acordes por sección (aproximados por IA), metrónomo y
/// bucle A–B para repetir un pedazo de la canción.
Future<void> showRehearsal(BuildContext context, Song song) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Rehearsal(song: song),
    );

/// Lo que se configuró en el ensayo sigue vivo al cerrar la hoja: bucle
/// A–B, velocidad y tono se mantienen hasta que cambia la canción.
class RehearsalSession {
  RehearsalSession._();
  static final RehearsalSession instance = RehearsalSession._();

  String key = '';
  Duration? a, b;
  bool _loop = false;
  double speed = 1, semi = 0;
  int bpm = 100;
  Duration pos = Duration.zero;
  StreamSubscription<Duration>? _posSub;
  // Vive lo que vive la app (servicio único): no se cancela.
  // ignore: cancel_subscriptions
  StreamSubscription<Song?>? _songSub;

  /// Avisa al reproductor para mostrar o quitar el indicador de ensayo.
  final ValueNotifier<int> changed = ValueNotifier<int>(0);
  void notify() => changed.value++;

  bool get loop => _loop;
  set loop(bool v) {
    _loop = v;
    EmbedBridge.instance.keepFast = v;
    _listen();
    notify();
  }

  /// Quita bucle, velocidad y tono (desde el indicador del reproductor).
  void stopAll() {
    final k = key;
    _reset(k);
    _listen();
  }

  bool get active => _loop || speed != 1 || semi != 0;

  void open(Song s) {
    final k = '${s.artist}|${s.title}'.toLowerCase();
    if (k != key) _reset(k);
    _listen();
  }

  void _reset(String k) {
    key = k;
    a = b = null;
    _loop = false;
    EmbedBridge.instance.keepFast = false;
    bpm = 100; // se vuelve a leer para la canción nueva
    notify();
    if (speed != 1 || semi != 0) {
      speed = 1;
      semi = 0;
      PlaybackService.instance.setRate(1, 1);
    }
  }

  /// Escucha la posición solo mientras la hoja está abierta o hay bucle
  /// (no gasta batería en reposo).
  bool sheetOpen = false;
  void _listen() {
    final need = sheetOpen || _loop;
    if (need && _posSub == null) {
      _posSub = PlaybackService.instance.position.listen((p) {
        pos = p;
        final x = a, y = b;
        if (_loop && x != null && y != null && y > x && p >= y) {
          PlaybackService.instance.seek(x);
        }
      });
    } else if (!need) {
      _posSub?.cancel();
      _posSub = null;
    }
    // Al cambiar de canción se apaga todo.
    _songSub ??= PlaybackService.instance.currentSong.listen((s) {
      if (s == null) return;
      final k = '${s.artist}|${s.title}'.toLowerCase();
      if (key.isNotEmpty && k != key) {
        _reset(k);
        _listen();
        onSongChanged?.call();
      }
    });
  }

  /// La hoja abierta se cierra si cambia la canción (sus datos ya no
  /// corresponden).
  VoidCallback? onSongChanged;

  void close() {
    sheetOpen = false;
    onSongChanged = null;
    _listen();
  }
}

class _Rehearsal extends StatefulWidget {
  final Song song;
  const _Rehearsal({required this.song});

  @override
  State<_Rehearsal> createState() => _RehearsalState();
}

class _RehearsalState extends State<_Rehearsal> {
  Map? _info;
  bool _loading = true;
  final RehearsalSession _ses = RehearsalSession.instance;
  int get _bpm => _ses.bpm;
  set _bpm(int v) => _ses.bpm = v;
  bool _metro = false;
  Timer? _tick;
  bool _beat = false;
  Duration? get _a => _ses.a;
  set _a(Duration? v) => _ses.a = v;
  Duration? get _b => _ses.b;
  set _b(Duration? v) => _ses.b = v;
  bool get _loop => _ses.loop;
  set _loop(bool v) => _ses.loop = v;
  Duration get _pos => _ses.pos;
  double get _speed => _ses.speed;
  set _speed(double v) => _ses.speed = v;
  double get _semi => _ses.semi;
  set _semi(double v) => _ses.semi = v;
  bool _rateOk = false;

  @override
  void initState() {
    super.initState();
    _ses.sheetOpen = true;
    _ses.open(widget.song);
    _ses.onSongChanged = () {
      if (mounted) Navigator.of(context).maybePop();
    };
    _load();
    PlaybackService.instance.rateAvailable().then((v) {
      if (mounted) setState(() => _rateOk = v);
    });
  }

  @override
  void dispose() {
    // Bucle, velocidad y tono siguen; el metrónomo se detiene.
    _ses.close();
    _tick?.cancel();
    super.dispose();
  }

  String get _ck =>
      'rehearsal_${widget.song.artist.toLowerCase()}|${widget.song.title.toLowerCase()}';

  Future<void> _load() async {
    final s = widget.song;
    dynamic j;
    // Caché: la misma canción no vuelve a gastar IA (30 días).
    try {
      final sp = await Prefs.get();
      final raw = sp.getString(_ck);
      if (raw != null) {
        final m = jsonDecode(raw) as Map;
        if (DateTime.now().millisecondsSinceEpoch - (m['at'] as num) <
            const Duration(days: 30).inMilliseconds) {
          j = m['j'];
        }
      }
    } catch (e) { AppLog.w('rehearsal_sheet', e); }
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
          await sp.setString(_ck,
              jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'j': j}));
        }
      } catch (e) { AppLog.w('rehearsal_sheet', e); }
    }
    if (!mounted) return;
    setState(() {
      _info = j is Map ? j : null;
      final b = (_info?['bpm'] as num?)?.round();
      // Solo la primera vez: si ya lo ajustaste, se respeta.
      if (b != null && b >= 40 && b <= 240 && _bpm == 100) _bpm = b;
      _loading = false;
    });
  }

  /// Metrónomo sin desfase: cada golpe se agenda contra un reloj (no se
  /// acumula el retraso de cada Timer) y el 1 de cada compás de 4 va
  /// acentuado (vibración fuerte y luz más grande).
  final Stopwatch _clock = Stopwatch();
  int _count = 0;
  bool _accent = false;

  void _toggleMetro() {
    _tick?.cancel();
    setState(() => _metro = !_metro);
    if (!_metro) {
      _clock.stop();
      return;
    }
    _count = 0;
    _clock
      ..reset()
      ..start();
    _schedule();
  }

  void _schedule() {
    if (!_metro) return;
    final period = 60000 / _bpm;
    final due = (_count * period).round();
    final wait = due - _clock.elapsedMilliseconds;
    _tick = Timer(Duration(milliseconds: wait < 0 ? 0 : wait), () {
      if (!_metro || !mounted) return;
      final first = _count % 4 == 0;
      SystemSound.play(SystemSoundType.click);
      first ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();
      setState(() {
        _beat = !_beat;
        _accent = first;
      });
      _count++;
      _schedule();
    });
  }

  void _setBpm(int v) {
    setState(() => _bpm = v.clamp(40, 240));
    if (_metro) {
      _metro = false;
      _toggleMetro();
    }
  }

  String _fmt(Duration? d) {
    if (d == null) return '--:--';
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Widget _fact(String k, String? v) => (v == null || v.trim().isEmpty)
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 110,
                child: Text(k, style: TextStyle(color: context.palette.textDim))),
            Expanded(
                child: Text(v,
                    style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        );

  String get _semiLabel {
    final n = _semi.round();
    return n == 0 ? 'Original' : '${n > 0 ? '+' : ''}$n st';
  }

  Future<void> _applyRate() async {
    // 2^(semitonos/12) es el factor de tono.
    final pitch = math.pow(2, _semi.round() / 12).toDouble();
    final ok = await PlaybackService.instance.setRate(_speed, pitch);
    _ses.notify();
    if (!ok && mounted) setState(() => _rateOk = false);
  }

  Future<void> _openTab(String base) async {
    final q = Uri.encodeQueryComponent('${widget.song.artist} ${widget.song.title}');
    try {
      await launchUrl(Uri.parse('$base$q'), mode: LaunchMode.externalApplication);
    } catch (e) { AppLog.w('rehearsal_sheet', e); }
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    final secs = (i?['secciones'] as List?) ?? const [];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Modo ensayo',
              style: context.type.oswald(22).copyWith(color: AppColors.text)),
          Text('${widget.song.title} — ${widget.song.artist}',
              style: TextStyle(color: context.palette.textDim)),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (i == null)
            Text('No pude consultar la IA ahora. El metrónomo y el bucle sí funcionan.',
                style: TextStyle(color: context.palette.textDim))
          else ...[
            if (i['segura'] == false)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('La IA no está segura de esta canción: tómalo como punto de partida.',
                    style: TextStyle(color: context.palette.amber)),
              ),
            _fact('Tonalidad', '${i['tonalidad'] ?? ''}'),
            _fact('Tempo', i['bpm'] == null ? null : '${i['bpm']} BPM'),
            _fact('Afinación', '${i['afinacion'] ?? ''}'),
            _fact('Dificultad', '${i['dificultad'] ?? ''}'),
            if (secs.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Acordes por sección',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              for (final s in secs)
                if (s is Map)
                  _fact('${s['nombre'] ?? ''}', '${s['acordes'] ?? ''}'),
            ],
            if ('${i['consejo'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('${i['consejo']}',
                  style: TextStyle(color: context.palette.textDim, height: 1.4)),
            ],
            const SizedBox(height: 4),
            Text('Aproximado por IA: compruébalo de oído.',
                style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
          ],
          const Divider(height: 28),
          // Metrónomo
          Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              width: _metro && _accent ? 20 : 14,
              height: _metro && _accent ? 20 : 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _metro && (_beat || _accent)
                    ? context.palette.amber
                    : context.palette.surfaceHigh,
              ),
            ),
            const SizedBox(width: 10),
            const Text('Metrónomo', style: TextStyle(fontWeight: FontWeight.w800)),
            const Spacer(),
            IconButton(
                tooltip: 'Más lento',
                onPressed: () => _setBpm(_bpm - 5),
                icon: const Icon(Icons.remove_rounded)),
            Text('$_bpm BPM', style: const TextStyle(fontWeight: FontWeight.w700)),
            IconButton(
                tooltip: 'Más rápido',
                onPressed: () => _setBpm(_bpm + 5),
                icon: const Icon(Icons.add_rounded)),
            IconButton(
              tooltip: _metro ? 'Detener metrónomo' : 'Iniciar metrónomo',
              onPressed: _toggleMetro,
              icon: Icon(_metro ? Icons.stop_circle_rounded : Icons.play_circle_rounded,
                  color: context.palette.amber, size: 32),
            ),
          ]),
          const SizedBox(height: 8),
          // Bucle A–B
          const Text('Repetir un pedazo (A–B)',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton(
                onPressed: () => setState(() => _a = _pos),
                child: Text('A: ${_fmt(_a)}')),
            OutlinedButton(
                onPressed: () => setState(() => _b = _pos),
                child: Text('B: ${_fmt(_b)}')),
            FilterChip(
              label: const Text('Repetir'),
              selected: _loop,
              onSelected: (_a != null && _b != null && _b! > _a!)
                  ? (v) {
                      setState(() => _loop = v);
                      if (v) PlaybackService.instance.seek(_a!);
                    }
                  : null,
            ),
          ]),
          const SizedBox(height: 4),
          Text('Toca A al empezar el pedazo y B al terminar. El bucle, la velocidad y el tono siguen al cerrar esta hoja y se apagan al cambiar de canción.',
              style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
          const SizedBox(height: 14),
          const Text('Velocidad y tono', style: TextStyle(fontWeight: FontWeight.w800)),
          if (!_rateOk)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  'Disponible con canciones guardadas en el teléfono o tus MP3. '
                  'Descarga esta canción para practicarla más lenta.',
                  style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
            )
          else ...[
            // Nombre y valor arriba, barra abajo: con letra grande ya no se
            // parte en «Veloci-dad» ni «Orig-inal».
            Row(children: [
              const Expanded(child: Text('Velocidad')),
              Text('${(_speed * 100).round()} %',
                  style: TextStyle(color: context.palette.textDim)),
            ]),
            Row(children: [
              Expanded(
                child: Slider(
                  value: _speed,
                  min: 0.5,
                  max: 1.25,
                  divisions: 15,
                  label: '${(_speed * 100).round()} %',
                  semanticFormatterCallback: (v) => 'Velocidad ${(v * 100).round()} por ciento',
                  onChanged: (v) => setState(() => _speed = v),
                  onChangeEnd: (_) => _applyRate(),
                ),
              ),
            ]),
            Row(children: [
              const Expanded(child: Text('Tono')),
              Text(_semiLabel, style: TextStyle(color: context.palette.textDim)),
            ]),
            Row(children: [
              Expanded(
                child: Slider(
                  value: _semi,
                  min: -6,
                  max: 6,
                  divisions: 12,
                  label: _semiLabel,
                  semanticFormatterCallback: (_) => 'Tono $_semiLabel',
                  onChanged: (v) => setState(() => _semi = v),
                  onChangeEnd: (_) => _applyRate(),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 10),
          const Text('Tablatura', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => _openTab(
                  'https://www.songsterr.com/?pattern='),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Songsterr'),
            ),
            OutlinedButton.icon(
              onPressed: () => _openTab(
                  'https://www.ultimate-guitar.com/search.php?search_type=title&value='),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Ultimate Guitar'),
            ),
          ]),
        ]),
      ),
    );
  }
}
