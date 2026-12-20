import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/cover_art.dart';
import 'live_viewmodel.dart';

/// Bitácora de discos: estantería de discos escuchados completos, % de cada
/// discografía e insignias.
class RecordLogScreen extends ConsumerWidget {
  const RecordLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recordShelfProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Bitácora de discos')),
      body: Builder(
        builder: (context) {
          if (async.isLoading) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text('Revisando tus discos…', style: TextStyle(color: context.palette.textDim)),
              ]),
            );
          }
          final r = async.value ?? const RecordShelf([], []);
          final d = r.discographies;
          if (d.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                    'Escucha más música (o revisa la conexión) y aquí aparece tu estantería.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.palette.textDim)),
              ),
            );
          }
          final shelf = r.shelf;
          final badges = r.badges;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(r.title,
                  style: context.type.oswald(20).copyWith(color: AppColors.text)),
              const SizedBox(height: 8),
              if (shelf.isEmpty)
                Text('Escucha un disco entero y aparece aquí.',
                    style: TextStyle(color: context.palette.textDim))
              else
                SizedBox(
                  height: 120,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final a in shelf)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: SizedBox(
                          width: 90,
                          child: Column(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: CoverArt(url: a.cover, size: 90),
                            ),
                            const SizedBox(height: 4),
                            Text(a.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: AppType.micro)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              if (badges.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final b in badges)
                    Chip(
                      avatar: Icon(Icons.military_tech_rounded, color: context.palette.amber),
                      label: Text(b),
                    ),
                ]),
              ],
              const SizedBox(height: 16),
              for (final x in d) ...[
                Text(RecordShelf.header(x),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                for (final a in x.albums)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(
                        child: Text(RecordShelf.albumName(a),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      SizedBox(
                        width: 90,
                        child: LinearProgressIndicator(
                          value: a.pct,
                          minHeight: 6,
                          color: a.complete ? context.palette.amber : context.palette.textDim,
                          backgroundColor: context.palette.surfaceHigh,
                          semanticsLabel: a.title,
                          semanticsValue: '${a.heard} de ${a.total} canciones',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${a.heard}/${a.total}',
                          style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
                    ]),
                  ),
                const SizedBox(height: 14),
              ],
            ],
          );
        },
      ),
    );
  }
}
