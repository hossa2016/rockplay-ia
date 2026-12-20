import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../theme/app_theme.dart';

final SpeechToText _stt = SpeechToText();
bool _sttReady = false;
String? _locale;

/// Dictado por voz (el mismo de Google en Android). Muestra lo que va
/// entendiendo y devuelve el texto final, o null si se cancela.
Future<String?> listenVoice(BuildContext context, {String hint = 'Habla ahora…'}) async {
  try {
    if (!_sttReady) {
      _sttReady = await _stt.initialize();
      if (_sttReady) {
        // Español (Colombia si está; si no, cualquier español).
        final ls = await _stt.locales();
        final es = ls.where((l) => l.localeId.toLowerCase().startsWith('es'));
        _locale = (es.where((l) => l.localeId.toLowerCase().contains('co')).firstOrNull ??
                es.firstOrNull)
            ?.localeId;
      }
    }
  } catch (_) {
    _sttReady = false;
  }
  if (!context.mounted) return null;
  if (!_sttReady) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        persist: false,
        content: Text(
            'El dictado por voz no está disponible. Revisa el permiso del micrófono y que tengas la app de Google.')));
    return null;
  }
  return showDialog<String>(
    context: context,
    builder: (_) => _VoiceDialog(hint: hint),
  );
}

class _VoiceDialog extends StatefulWidget {
  final String hint;
  const _VoiceDialog({required this.hint});
  @override
  State<_VoiceDialog> createState() => _VoiceDialogState();
}

class _VoiceDialogState extends State<_VoiceDialog> {
  String _text = '';
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: _locale,
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (r) {
        if (!mounted) return;
        setState(() => _text = r.recognizedWords);
        if (r.finalResult && !_done) {
          _done = true;
          final t = _text.trim();
          Future.delayed(const Duration(milliseconds: 400), () {
            if (mounted) Navigator.pop(context, t.isEmpty ? null : t);
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _stt.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.mic_rounded, size: 48, color: context.palette.amber),
        const SizedBox(height: 12),
        Text(_text.isEmpty ? widget.hint : _text,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: AppType.titleSm,
                color: _text.isEmpty ? context.palette.textDim : null)),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        if (_text.trim().isNotEmpty)
          FilledButton(
              onPressed: () => Navigator.pop(context, _text.trim()),
              child: const Text('Listo')),
      ],
    );
  }
}
