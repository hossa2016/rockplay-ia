import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/section_header.dart';
import 'stats_viewmodel.dart';

/// «Tu mes en rock»: tarjeta vertical para compartir (como el Wrapped, pero
/// cada mes).
class MonthCardScreen extends ConsumerStatefulWidget {
  final MonthSummary summary;
  const MonthCardScreen({super.key, required this.summary});

  @override
  ConsumerState<MonthCardScreen> createState() => _MonthCardScreenState();
}

class _MonthCardScreenState extends ConsumerState<MonthCardScreen> {
  final GlobalKey _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      // 1080 px de ancho.
      final img = await b.toImage(pixelRatio: 1080 / b.size.width);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/tu_mes_${widget.summary.month}.png');
      await f.writeAsBytes(data!.buffer.asUint8List());
      await SharePlus.instance.share(
          ShareParams(files: [XFile(f.path, mimeType: 'image/png')]));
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
    final s = widget.summary;
    final g = ref.read(statsRepositoryProvider).general;
    // Colores del estilo y del modo elegidos (no fijos).
    final colors = [context.palette.redBtn, context.palette.amber, context.palette.bg];
    return Scaffold(
      appBar: AppBar(
          title: AppTitle(s.isYear ? 'Tu año' : 'Tu mes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          RepaintBoundary(
            key: _key,
            // Imagen sin esquinas transparentes y con letra fija (no se
            // desborda con la letra grande del teléfono).
            child: MediaQuery.withNoTextScaling(child: AspectRatio(
              aspectRatio: 9 / 16,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                    stops: const [0, 0.45, 1],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g ? 'Tu ${s.month} en Pulso' : 'TU ${s.month.toUpperCase()} EN ROCK',
                        style: g
                            ? const TextStyle(fontSize: AppType.title, fontWeight: FontWeight.w800, color: Colors.white)
                            : context.type.oswald(26)),
                    const Spacer(),
                    Text('${s.plays}',
                        style: context.type.oswald(72, height: 1)),
                    Text('escuchas · unas ${s.hours} horas',
                        style: const TextStyle(color: Colors.white70, fontSize: AppType.body)),
                    const SizedBox(height: 22),
                    Text(g ? 'Tus artistas' : 'TUS BANDAS',
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: AppType.caption,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    for (var i = 0; i < s.artists.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('${i + 1}. ${s.artists[i].name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: i == 0 ? 22 : 16,
                                fontWeight: i == 0 ? FontWeight.w900 : FontWeight.w600)),
                      ),
                    if (s.songs.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(g ? 'Tu canción' : 'TU CANCIÓN',
                          style: const TextStyle(
                              color: Colors.white70,
                              fontSize: AppType.caption,
                              letterSpacing: 1.5,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(s.songs.first.name.replaceFirst('|', ' · '),
                          maxLines: 2,
                          style: const TextStyle(
                              color: Colors.white, fontSize: AppType.bodyLg, fontWeight: FontWeight.w700)),
                    ],
                    const Spacer(),
                    Text(g ? 'Pulso' : 'ROCKPLAY IA',
                        style: const TextStyle(
                            color: Colors.white54,
                            fontSize: AppType.caption,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            )),
          ),
          const SizedBox(height: 18),
          AppButton.primary(
            label: _busy ? 'Creando…' : 'Compartir',
            icon: Icons.share_rounded,
            onPressed: _busy ? null : _share,
          ),
        ],
      ),
    );
  }
}
