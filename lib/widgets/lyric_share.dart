import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/song.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';
import 'rock_decor.dart';

/// Tarjeta con una frase de la letra para compartir como imagen
/// (WhatsApp, estados de Instagram…). Se abre al mantener pulsada una línea.
Future<void> showLyricShare(BuildContext context,
    {required String line, String translation = '', required Song song}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    builder: (_) => _LyricShareSheet(line: line, translation: translation, song: song),
  );
}

class _LyricShareSheet extends StatefulWidget {
  final String line;
  final String translation;
  final Song song;
  const _LyricShareSheet(
      {required this.line, required this.translation, required this.song});

  @override
  State<_LyricShareSheet> createState() => _LyricShareSheetState();
}

class _LyricShareSheetState extends State<_LyricShareSheet> {
  final GlobalKey _key = GlobalKey();
  bool _busy = false;
  bool _withEs = true;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1080 / b.size.width);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/frase_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(data!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(
          files: [XFile(f.path, mimeType: 'image/png')],
          text: '🎸 ${widget.song.title} — ${widget.song.artist}'));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No se pudo crear la imagen.')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final g = MusicModeService.general;
    final es = widget.translation.trim();
    final card = RepaintBoundary(
      key: _key,
      // Letra fija: la imagen sale igual con cualquier tamaño de letra.
      child: MediaQuery.withNoTextScaling(
        child: AspectRatio(
          aspectRatio: 4 / 5,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [context.palette.redBtn, context.palette.bg],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!g) const PickLogo(size: 30),
                const Spacer(),
                Text('“${widget.line}”',
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.oswald(30, height: 1.15)),
                if (_withEs && es.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(es,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: AppType.bodyLg, height: 1.3)),
                ],
                const Spacer(),
                Text(widget.song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: AppType.bodyLg,
                        fontWeight: FontWeight.w800)),
                Text(widget.song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: AppType.bodySm)),
                const SizedBox(height: 10),
                Text(g ? 'PULSO' : 'ROCKPLAY IA',
                    style: const TextStyle(
                        color: Colors.white54,
                        fontSize: AppType.micro,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.look.title('Compartir frase'),
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Center(child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320), child: card)),
            if (es.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Incluir traducción'),
                value: _withEs,
                onChanged: (v) => setState(() => _withEs = v),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _share,
              icon: const Icon(Icons.share_rounded),
              label: Text(_busy ? 'Creando…' : 'Compartir imagen'),
            ),
          ],
        ),
      ),
    );
  }
}
