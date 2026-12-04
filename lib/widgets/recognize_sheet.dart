import 'package:flutter/material.dart';

import '../screens/ai_settings_screen.dart';
import '../services/playback_service.dart';
import '../services/recognizer.dart';
import '../theme/app_theme.dart';
import 'playback_ui.dart';

/// Hoja «¿Qué suena?»: escucha, muestra el resultado y devuelve el texto
/// para buscarlo («Artista Canción»), o null.
Future<String?> showRecognizeSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    builder: (_) => const _RecognizeSheet(),
  );
}

class _RecognizeSheet extends StatefulWidget {
  const _RecognizeSheet();
  @override
  State<_RecognizeSheet> createState() => _RecognizeSheetState();
}

class _RecognizeSheetState extends State<_RecognizeSheet> {
  // 0 escuchando · 1 resultado · 2 no la reconocí · 3 error · 4 sin clave
  int _state = 0;
  Recognized? _r;
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    setState(() => _state = 0);
    // La música de la app taparía la del lugar: se pausa mientras escucha.
    if (PlaybackUi.instance.playing.value) {
      await PlaybackService.instance.pause();
    }
    try {
      final r = await Recognizer.instance.listen();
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
          Icon(Icons.hearing_rounded, size: 56, color: AppColors.amber),
          const SizedBox(height: 12),
          const Text('Escuchando…',
              style: TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Acerca el teléfono a la música unos segundos.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDim)),
          const SizedBox(height: 18),
          const LinearProgressIndicator(),
        ]);
      case 1:
        final r = _r!;
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('SUENA', style: TextStyle(color: AppColors.amber, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
          const SizedBox(height: 6),
          Text(r.title, style: AppType.oswald(26, height: 1.15)),
          Text(r.artist, style: TextStyle(fontSize: AppType.body, color: AppColors.textDim)),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, '${r.artist} ${r.title}'),
            icon: const Icon(Icons.search_rounded),
            label: const Text('Buscar y escuchar'),
          ),
          TextButton(onPressed: _go, child: const Text('Escuchar otra')),
        ]);
      case 2:
        body = _info(Icons.help_outline_rounded, 'No la reconocí',
            'Prueba más cerca de la música o cuando suene el coro.');
      case 4:
        body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _infoBox(Icons.key_rounded, 'Falta una clave',
              'Para reconocer canciones se usa AudD. Pega tu clave en Ajustes → Inteligencia artificial → AudD.'),
          const SizedBox(height: 12),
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
          Icon(i, size: 48, color: AppColors.amber),
          const SizedBox(height: 10),
          Text(t, style: const TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(m, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textDim)),
        ],
      );

  Widget _info(IconData i, String t, String m) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _infoBox(i, t, m),
          const SizedBox(height: 12),
          FilledButton(onPressed: _go, child: const Text('Intentar de nuevo')),
        ],
      );
}
