import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/download_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/music_card.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';

/// «Descargadas» (de internet) o «Mis MP3» (archivos propios).
class OfflineScreen extends StatefulWidget {
  final bool mp3;
  const OfflineScreen({super.key, this.mp3 = false});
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
    if (ok == true) await _dl.clear(mp3: widget.mp3);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: AppTitle(widget.mp3 ? 'Mis MP3' : 'Descargadas'),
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
          final items = _dl.itemsOf(mp3: widget.mp3);
          final songs = [for (final o in items) o.song];
          final bytes = items.fold<int>(0, (a, o) => a + o.bytes);
          final src = widget.mp3 ? 'Mis MP3' : 'Descargadas';
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  '${items.length} ${items.length == 1 ? 'canción' : 'canciones'} · ${_mb(bytes)} · suenan sin datos ni wifi',
                  style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(children: [
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: songs.isEmpty
                            ? null
                            : () => playSongs(context, songs, 0, source: src),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Reproducir',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Aleatorio: toda la lista en desorden.
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: songs.isEmpty
                            ? null
                            : () => playSongs(
                                context, List<Song>.of(songs)..shuffle(), 0,
                                source: src),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Aleatorio',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ]),
                  if (widget.mp3) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _importing ? null : _import,
                        icon: const Icon(Icons.add_rounded),
                        label: Text(_importing ? 'Copiando…' : 'Agregar MP3'),
                      ),
                    ),
                  ],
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
                StateMessage(
                  icon: widget.mp3
                      ? Icons.library_music_outlined
                      : Icons.download_for_offline_outlined,
                  title: widget.mp3 ? 'Aún no agregas MP3' : 'Nada descargado todavía',
                  message: widget.mp3
                      ? 'Toca «Agregar» y elige canciones de tu teléfono. Si se llaman «Artista - Título.mp3», la app separa el nombre sola.'
                      : 'Enciende «Guardar lo que escucho» en el menú ⋮ del reproductor, o toca «Descargar» en una canción.',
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
                      onTap: () => playSongs(context, songs, i, source: src),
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
