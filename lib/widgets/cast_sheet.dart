import 'package:flutter/material.dart';

import '../services/app_log.dart';
import '../services/cast_service.dart';
import '../services/download_service.dart';
import '../services/playback_service.dart';
import '../theme/app_theme.dart';
import '../services/playback_ui.dart';
import 'scroll_sheet.dart';

/// Hoja «Mandar a la TV»: Chromecast para la radio y tus canciones
/// guardadas; para las de YouTube, abrirlas en la app de YouTube de la TV.
Future<void> showCastSheet(BuildContext context,
    {required VoidCallback onYoutubeTv}) {
  return showScrollSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _CastSheet(onYoutubeTv: onYoutubeTv),
  );
}

class _CastSheet extends StatefulWidget {
  final VoidCallback onYoutubeTv;
  const _CastSheet({required this.onYoutubeTv});
  @override
  State<_CastSheet> createState() => _CastSheetState();
}

class _CastSheetState extends State<_CastSheet> {
  final _cast = CastService.instance;
  List<CastDevice>? _devices;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!_cast.active && _castable) _search();
  }

  /// ¿Lo que suena se puede mandar al Chromecast? (radio o guardada)
  bool get _castable {
    final s = PlaybackUi.instance.song.value;
    if (s == null) return false;
    return s.isRadio || DownloadService.instance.fileFor(s) != null;
  }

  Future<void> _search() async {
    setState(() {
      _devices = null;
      _error = null;
    });
    final d = await _cast.discover();
    if (mounted) setState(() => _devices = d);
  }

  Future<void> _send(CastDevice d) async {
    final pb = PlaybackUi.instance;
    final s = pb.song.value;
    if (s == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (s.isRadio) {
        await _cast.castRadio(d, s.url, s.title);
      } else {
        final q = pb.queue.value;
        final at = pb.index.value ?? -1;
        final i = at >= 0 && at < q.length && q[at].title == s.title
            ? at
            : q.indexWhere((x) => x.title == s.title && x.artist == s.artist);
        final n = await _cast.castSongs(
            d, q.isEmpty ? [s] : q, i < 0 ? 0 : i);
        if (n == 0) throw Exception('nada');
      }
      // El teléfono se calla: suena en la TV.
      await PlaybackService.instance.pause();
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      // El paso y el detalle técnico van al registro; en pantalla, una frase.
      AppLog.w('cast_sheet', 'Falló al ${_cast.lastStep}: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _error =
              'No pude conectar con «${d.name}». Revisa que el teléfono y la TV estén en el mismo Wi-Fi e inténtalo de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: ValueListenableBuilder<CastNow?>(
          valueListenable: _cast.now,
          builder: (context, now, _) {
            if (now != null) return _playing(now);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Mandar a la TV', style: context.type.oswald(AppType.title)),
                const SizedBox(height: 8),
                if (_castable) ..._deviceList() else ..._youtubeOnly(),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _youtubeOnly() => [
        Text(
            'Esta canción es de YouTube: el Chromecast no la recibe desde la app. Se abre en la app de YouTube de tu TV. La radio y tus canciones guardadas sí van directo al Chromecast.',
            style: TextStyle(color: context.palette.textDim)),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.smart_display_rounded),
          label: const Text('Ver en la TV (YouTube)'),
          onPressed: () {
            Navigator.pop(context);
            widget.onYoutubeTv();
          },
        ),
      ];

  List<Widget> _deviceList() {
    final d = _devices;
    return [
      Text(
          PlaybackUi.instance.song.value?.isRadio == true
              ? 'La radio sonará en tu Chromecast.'
              : 'Tus canciones guardadas de la cola sonarán en tu Chromecast, una tras otra.',
          style: TextStyle(color: context.palette.textDim)),
      const SizedBox(height: 8),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_error!, style: TextStyle(color: context.palette.redText)),
        ),
      if (d == null || _busy)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (d.isEmpty) ...[
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(
              'No encontré ningún Chromecast. Revisa que esté encendido y en el mismo wifi que el teléfono.'),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Buscar otra vez'),
          onPressed: _search,
        ),
      ] else
        for (final x in d)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 56,
            leading: Icon(Icons.cast_rounded, color: context.palette.amber),
            title: Text(x.name),
            onTap: () => _send(x),
          ),
    ];
  }

  Widget _playing(CastNow n) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.cast_connected_rounded, color: context.palette.amber),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Sonando en ${n.device}',
                  style: context.type.overline.copyWith(color: context.palette.amber)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(n.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w700)),
          Text(n.subtitle, style: TextStyle(color: context.palette.textDim)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.filled(
              iconSize: 32,
              tooltip: n.playing ? 'Pausar' : 'Reproducir',
              icon: Icon(n.playing
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
              onPressed: _cast.toggle,
            ),
            if (_cast.hasNext) ...[
              const SizedBox(width: 12),
              IconButton(
                iconSize: 32,
                tooltip: 'Siguiente',
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: _cast.next,
              ),
            ],
          ]),
          const SizedBox(height: 8),
          TextButton.icon(
            icon: const Icon(Icons.cast_rounded),
            label: const Text('Dejar de mandar a la TV'),
            onPressed: () => _cast.stop(),
          ),
        ],
      );
}
