import 'package:flutter/material.dart';

import '../features/ai_keys/ai_keys_screen.dart';
import '../services/playback_service.dart';
import '../services/recognizer.dart';
import '../services/song_id_apps.dart';
import '../services/radio_now.dart';
import '../theme/app_theme.dart';
import '../services/playback_ui.dart';
import 'scroll_sheet.dart';

/// Hoja «¿Qué suena?»: escucha, muestra el resultado y devuelve el texto
/// para buscarlo («Artista Canción»), o null.
/// Con [streamUrl] reconoce lo que suena en esa emisora (sin micrófono) y
/// lo muestra como «Ahora suena» en el reproductor de radio.
/// [autoStart] false: espera a que el usuario toque «Escuchar» (cuando la
/// abre otra app o el widget, no un toque dentro de RockPlay).
Future<String?> showRecognizeSheet(BuildContext context,
    {String? streamUrl, bool autoStart = true}) {
  return showScrollSheet<String>(
    context: context,
    backgroundColor: context.palette.surface,
    isScrollControlled: true,
    builder: (_) =>
        _RecognizeSheet(streamUrl: streamUrl, autoStart: autoStart),
  );
}

class _RecognizeSheet extends StatefulWidget {
  final String? streamUrl;
  final bool autoStart;
  const _RecognizeSheet({this.streamUrl, this.autoStart = true});
  @override
  State<_RecognizeSheet> createState() => _RecognizeSheetState();
}

class _RecognizeSheetState extends State<_RecognizeSheet> {
  // 0 escuchando · 1 resultado · 2 no la reconocí · 3 error · 4 sin clave
  // · 5 esperando a que toque «Escuchar»
  int _state = 5;
  // Nadie la reconoció a la primera: está escuchando otra vez, más rato.
  bool _retrying = false;
  Recognized? _r;
  String _msg = '';

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) _go();
  }

  Future<void> _go() async {
    setState(() {
      _state = 0;
      _retrying = false;
    });
    void retry() {
      if (mounted) setState(() => _retrying = true);
    }
    final radio = widget.streamUrl != null;
    // La música de la app taparía la del lugar: se pausa mientras escucha
    // (en la radio no: se escucha la señal directamente).
    if (!radio && PlaybackUi.instance.playing.value) {
      await PlaybackService.instance.pause();
    }
    try {
      final r = radio
          ? await Recognizer.instance
              .recognizeStream(widget.streamUrl!, onRetry: retry)
          : await Recognizer.instance.listen(onRetry: retry);
      if (radio && r != null) RadioNow.song.value = (r.artist, r.title);
      if (!mounted) return;
      setState(() {
        _r = r;
        _state = r == null ? 2 : 1;
      });
    } on RecognizeError catch (e) {
      if (!mounted) return;
      setState(() {
        _msg = e.message;
        _state = e.message == 'falta_clave' ? 4 : 3;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _msg = 'Algo falló al escuchar. Prueba de nuevo.';
        _state = 3;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (_state) {
      case 0:
        body = Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.hearing_rounded, size: 56, color: context.palette.amber),
          const SizedBox(height: 12),
          Text(_retrying ? 'Escuchando un poco más…' : 'Escuchando…',
              style: const TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
              _retrying
                  ? 'No la reconocí a la primera; lo intento otra vez.'
                  : widget.streamUrl != null
                      ? 'Escuchando la emisora unos segundos…'
                      : 'Acerca el teléfono a la música unos segundos.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.textDim)),
          const SizedBox(height: 18),
          const LinearProgressIndicator(),
        ]);
      case 5:
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.hearing_rounded, size: 56, color: context.palette.amber),
          const SizedBox(height: 12),
          const Text('¿Qué suena?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Toca «Escuchar» y acerca el teléfono a la música.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.textDim)),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _go,
            icon: const Icon(Icons.mic_rounded),
            label: const Text('Escuchar'),
          ),
        ]);
      case 1:
        final r = _r!;
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('SUENA', style: TextStyle(color: context.palette.amber, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
          const SizedBox(height: 6),
          Text(r.title, style: context.type.oswald(26, height: 1.15)),
          Text(r.artist, style: TextStyle(fontSize: AppType.body, color: context.palette.textDim)),
          const SizedBox(height: 18),
          if (widget.streamUrl != null)
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Listo'),
            )
          else
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, '${r.artist} ${r.title}'),
              icon: const Icon(Icons.search_rounded),
              label: const Text('Buscar y escuchar'),
            ),
          TextButton(onPressed: _go, child: const Text('Escuchar otra')),
        ]);
      case 2:
        body = _info(
            Icons.help_outline_rounded,
            'No la reconocí',
            widget.streamUrl != null
                ? 'Puede que estén hablando o en comerciales. Prueba cuando suene música.'
                : 'Prueba más cerca de la música o cuando suene el coro.');
      case 4:
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _infoBox(Icons.key_rounded, 'Falta una clave',
              'Para reconocerla aquí, pega tu clave gratis de AudioTag en Ajustes → Inteligencia artificial. O pregúntale a Shazam o a Google.'),
          const SizedBox(height: 12),
          ..._otherApps(),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const AiSettingsScreen()));
            },
            child: const Text('Ir a poner la clave'),
          ),
        ]);
      default:
        body = _info(Icons.error_outline_rounded, 'No se pudo', _msg);
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: body,
      ),
    );
  }

  Widget _infoBox(IconData i, String t, String m) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 48, color: context.palette.amber),
          const SizedBox(height: 10),
          Text(t, style: const TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(m, textAlign: TextAlign.center, style: TextStyle(color: context.palette.textDim)),
        ],
      );

  Widget _info(IconData i, String t, String m) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _infoBox(i, t, m),
          const SizedBox(height: 12),
          FilledButton(onPressed: _go, child: const Text('Intentar de nuevo')),
          ..._otherApps(),
        ],
      );

  /// Respaldo gratis: Shazam o Google (solo con el micrófono; en la radio
  /// la señal no la oyen otras apps).
  List<Widget> _otherApps() {
    if (widget.streamUrl != null) return const [];
    Future<void> open(Future<bool> Function() f, String name) async {
      final ok = await f();
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            persist: false, content: Text('No encontré $name en el teléfono.')));
      }
    }

    return [
      const SizedBox(height: 4),
      Row(children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => open(SongIdApps.shazam, 'Shazam'),
            child: const Text('Abrir Shazam'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton(
            onPressed: () => open(SongIdApps.google, 'la app de Google'),
            child: const Text('Preguntar a Google'),
          ),
        ),
      ]),
      const SizedBox(height: 8),
    ];
  }
}
