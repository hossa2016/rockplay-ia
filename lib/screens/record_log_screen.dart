import 'package:flutter/material.dart';

import '../services/record_log.dart';
import '../theme/app_theme.dart';
import '../widgets/cover_art.dart';

/// Bitácora de discos: estantería de discos escuchados completos, % de cada
/// discografía e insignias.
class RecordLogScreen extends StatelessWidget {
  const RecordLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bitácora de discos')),
      body: FutureBuilder<List<Discography>>(
        future: RecordLog.build(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text('Revisando tus discos…', style: TextStyle(color: context.palette.textDim)),
              ]),
            );
          }
          final d = snap.data ?? const <Discography>[];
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
          final shelf = d.expand((x) => x.albums).where((a) => a.complete).toList();
          final badges = RecordLog.badges(d);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text('Estantería: ${shelf.length} ${shelf.length == 1 ? 'disco completo' : 'discos completos'}',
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
                                style: const TextStyle(fontSize: 11)),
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
                Text('${x.artist} · ${(x.pct * 100).round()} % de la discografía',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                for (final a in x.albums)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(
                        child: Text('${a.title}${a.year != null ? ' (${a.year})' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      SizedBox(
                        width: 90,
                        child: LinearProgressIndicator(
                          value: a.pct,
                          minHeight: 6,
                          color: a.complete ? context.palette.amber : context.palette.textDim,
                          backgroundColor: context.palette.surfaceHigh,
                          semanticsLabel: '${a.title}',
                          semanticsValue: '${a.heard} de ${a.total} canciones',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${a.heard}/${a.total}',
                          style: TextStyle(color: context.palette.textDim, fontSize: 12)),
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
