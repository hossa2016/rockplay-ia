import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/download_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/music_card.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';

/// «Sin internet»: canciones descargadas y MP3 propios.
class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  final DownloadService _dl = DownloadService.instance;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _dl.load();
  }

  String _mb(int b) => '${(b / (1024 * 1024)).toStringAsFixed(b > 100 * 1024 * 1024 ? 0 : 1)} MB';

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.audio, allowMultiple: true);
      if (r != null) {
        var n = 0;
        for (final f in r.files) {
          if (f.path == null) continue;
          await _dl.importFile(f.path!, f.name);
          n++;
        }
        if (mounted && n > 0) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(n == 1 ? 'Se agregó 1 canción.' : 'Se agregaron $n canciones.')));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No pude abrir esos archivos.')));
      }
    }
    if (mounted) setState(() => _importing = false);
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar todo lo guardado?'),
        content: const Text('Se liberará el espacio. Tus favoritos y listas no se tocan.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Borrar', style: TextStyle(color: AppColors.redText))),
        ],
      ),
    );
    if (ok == true) await _dl.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: AppTitle('Sin internet'),
        actions: [
          IconButton(
            tooltip: 'Borrar todo',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _confirmClear,
          ),
        ],
      ),
      bottomNavigationBar: const SafeArea(top: false, child: MiniPlayer()),
      body: ValueListenableBuilder<int>(
        valueListenable: _dl.revision,
        builder: (context, _, __) {
          final items = _dl.items;
          final songs = _dl.songs;
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  '${items.length} ${items.length == 1 ? 'canción' : 'canciones'} · ${_mb(_dl.totalBytes)} · suenan sin datos ni wifi',
                  style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: songs.isEmpty
                          ? null
                          : () => playSongs(context, songs, 0, source: 'Sin internet'),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Reproducir'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _importing ? null : _import,
                      icon: const Icon(Icons.library_music_outlined),
                      label: Text(_importing ? 'Copiando…' : 'Mis MP3',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ]),
              ),
              ValueListenableBuilder<Map<String, double>>(
                valueListenable: _dl.progress,
                builder: (context, p, _) => p.isEmpty
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                p.length == 1
                                    ? 'Descargando 1 canción…'
                                    : 'Descargando ${p.length} canciones…',
                                style: TextStyle(color: AppColors.amber)),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                                value: p.values.reduce((a, b) => a + b) / p.length),
                          ],
                        ),
                      ),
              ),
              if (items.isEmpty)
                const StateMessage(
                  icon: Icons.download_for_offline_outlined,
                  title: 'Nada guardado todavía',
                  message:
                      'En el menú ⋮ de una canción toca «Descargar», o agrega tus MP3 con «Mis MP3».',
                )
              else
                for (var i = 0; i < items.length; i++)
                  Dismissible(
                    key: ValueKey(items[i].path),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: AppColors.red.withValues(alpha: 0.33),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      child: const Icon(Icons.delete_outline_rounded),
                    ),
                    onDismissed: (_) => _dl.remove(items[i].song),
                    child: MusicCard(
                      song: items[i].song,
                      onTap: () => playSongs(context, songs, i, source: 'Sin internet'),
                      trailing: Text(_mb(items[i].bytes),
                          style: TextStyle(
                              color: AppColors.textFaint, fontSize: AppType.caption)),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
