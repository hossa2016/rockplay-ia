import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_theme.dart';
import 'rock_decor.dart';
import 'scroll_sheet.dart';
import '../theme/swatch.dart';

/// Tarjeta con imagen para compartir (quiniela, pasaporte, bitácora):
/// título grande, líneas de datos y, si hay, un código para un amigo.
Future<void> showCardShare(BuildContext context,
    {required String kicker,
    required String title,
    required List<String> lines,
    String code = '',
    String text = ''}) {
  return showScrollSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    builder: (_) => _CardShare(
        kicker: kicker, title: title, lines: lines, code: code, text: text),
  );
}

class _CardShare extends StatefulWidget {
  final String kicker, title, code, text;
  final List<String> lines;
  const _CardShare(
      {required this.kicker,
      required this.title,
      required this.lines,
      required this.code,
      required this.text});

  @override
  State<_CardShare> createState() => _CardShareState();
}

class _CardShareState extends State<_CardShare> {
  final GlobalKey _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 1080 / b.size.width);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/tarjeta_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(data!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(
          files: [XFile(f.path, mimeType: 'image/png')],
          text: widget.text.isNotEmpty ? widget.text : widget.title));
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
    final card = RepaintBoundary(
      key: _key,
      child: AspectRatio(
        aspectRatio: 4 / 5,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Swatch.shareRed, Swatch.shareInk],
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.kicker.toUpperCase(),
                style: const TextStyle(
                    color: Swatch.rockAmberSoft,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w800,
                    fontSize: AppType.label)),
            const SizedBox(height: 10),
            Text(widget.title,
                style: context.type.oswald(34, color: Colors.white, height: 1.05)),
            const SizedBox(height: 16),
            for (final l in widget.lines.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(l,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Swatch.shareText, fontSize: AppType.body)),
              ),
            const Spacer(),
            if (widget.code.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('Código: ${widget.code}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1)),
              ),
            const SizedBox(height: 12),
            Row(children: [
              const PickLogo(size: 22),
              const SizedBox(width: 8),
              Text('RockPlay IA',
                  style: context.type.oswald(16, color: Colors.white)),
            ]),
          ]),
        ),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360), child: card),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
            onPressed: _busy ? null : _share,
            icon: const Icon(Icons.share_rounded),
            label: const Text('Compartir imagen'),
          ),
        ]),
      ),
    );
  }
}
