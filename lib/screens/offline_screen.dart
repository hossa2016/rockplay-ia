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
import '../services/music_mode.dart';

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
  final TextEditingController _qc = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _qc.dispose();
    super.dispose();
  }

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

  Future<void> _claim(int n) async {
    final here = MusicModeService.general ? 'Pulso' : 'RockPlay IA';
    final other = MusicModeService.general ? 'RockPlay IA' : 'Pulso';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Dejar $n solo en $here?'),
        content: Text(
            'Son canciones guardadas antes de separar por modo; hoy se ven en los dos. Dejarán de verse en $other. No se borra nada.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Dejar aquí')),
        ],
      ),
    );
    if (ok == true) await _dl.claimShared(mp3: widget.mp3);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: AppTitle(widget.mp3 ? 'Mis MP3' : 'Descargadas'),
        actions: [
          // Las guardadas antes de separar por modo se ven en los dos;
          // aquí se pueden dejar solo en este.
          ValueListenableBuilder<int>(
            valueListenable: _dl.revision,
            builder: (context, _, __) {
              final n = _dl.sharedCount(mp3: widget.mp3);
              if (n == 0) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'Dejar solo en este modo',
                icon: const Icon(Icons.drive_file_move_outline),
                onPressed: () => _claim(n),
              );
            },
          ),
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
          final all = _dl.itemsOf(mp3: widget.mp3);
          final q = _q.trim().toLowerCase();
          // Buscador: con miles de canciones hace falta encontrar rápido.
          final items = q.isEmpty
              ? all
              : [
                  for (final o in all)
                    if ('${o.song.title} ${o.song.artist}'.toLowerCase().contains(q)) o
                ];
          final songs = [for (final o in items) o.song];
          final bytes = _dl.totalBytesOf(mp3: widget.mp3);
          final src = widget.mp3 ? 'Mis MP3' : 'Descargadas';
          final head = <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  '${all.length} ${all.length == 1 ? 'canción' : 'canciones'} · ${_mb(bytes)} · suenan sin datos ni wifi',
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
              if (all.length > 20)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _qc,
                    onChanged: (v) => setState(() => _q = v),
                    decoration: InputDecoration(
                      hintText: 'Buscar en ${widget.mp3 ? 'mis MP3' : 'descargadas'}',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Borrar búsqueda',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(() {
                                _qc.clear();
                                _q = '';
                              })),
                    ),
                  ),
                ),
              if (items.isEmpty)
                StateMessage(
                  icon: widget.mp3
                      ? Icons.library_music_outlined
                      : Icons.download_for_offline_outlined,
                  title: q.isNotEmpty
                      ? 'Nada con «$_q»'
                      : (widget.mp3 ? 'Aún no agregas MP3' : 'Nada descargado todavía'),
                  message: q.isNotEmpty
                      ? 'Prueba con otra palabra.'
                      : widget.mp3
                          ? 'Toca «Agregar MP3» y elige canciones de tu teléfono. Si se llaman «Artista - Título.mp3», la app separa el nombre sola.'
                          : 'Enciende «Guardar lo que escucho» en el menú ⋮ del reproductor, o toca «Descargar» en una canción.',
                ),
          ];
          // Solo se dibujan las filas que se ven (antes se armaban todas).
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: head.length + items.length,
            itemBuilder: (context, n) {
              if (n < head.length) return head[n];
              final i = n - head.length;
              final o = items[i];
              return Dismissible(
                key: ValueKey(o.path),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: AppColors.red.withValues(alpha: 0.33),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: const Icon(Icons.delete_outline_rounded),
                ),
                onDismissed: (_) => _dl.remove(o.song),
                child: MusicCard(
                  song: o.song,
                  onTap: () => playSongs(context, songs, i, source: src),
                  trailing: Text(_mb(o.bytes),
                      style: TextStyle(
                          color: AppColors.textFaint, fontSize: AppType.caption)),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
