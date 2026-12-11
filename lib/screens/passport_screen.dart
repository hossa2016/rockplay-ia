import 'package:flutter/material.dart';

import '../services/concert_night.dart';
import '../widgets/card_share.dart';
import '../theme/app_theme.dart';

/// Pasaporte de conciertos: un sello por cada concierto al que fuiste, con
/// las canciones que sonaron y tu puntaje en la quiniela.
class PassportScreen extends StatelessWidget {
  const PassportScreen({super.key});

  static const _months = ['', 'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  String _pretty(String d) {
    final p = d.split('-');
    if (p.length != 3) return d;
    final m = int.tryParse(p[1]) ?? 0;
    return '${int.tryParse(p[2]) ?? p[2]} ${m > 0 && m < 13 ? _months[m] : p[1]} ${p[0]}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi pasaporte de conciertos')),
      body: FutureBuilder<List<Stamp>>(
        future: ConcertNight.passport(),
        builder: (context, snap) {
          final l = snap.data;
          if (l == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (l.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Todavía no hay sellos. Después de un concierto, abre «Prepárate» '
                  'de esa banda y toca «Fui: sellar en mi pasaporte».',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.palette.textDim, height: 1.4),
                ),
              ),
            );
          }
          final bands = {for (final s in l) s.band.toLowerCase()}.length;
          final venues = {for (final s in l) s.venue.toLowerCase()}..remove('');
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text('${l.length} conciertos · $bands bandas · ${venues.length} lugares',
                  style: context.type.oswald(20).copyWith(color: AppColors.text)),
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                onPressed: () => showCardShare(context,
                    kicker: 'Mi pasaporte de conciertos',
                    title: '${l.length} conciertos · $bands bandas',
                    lines: [
                      for (final s in l.take(6))
                        '${s.band} · ${_pretty(s.date)}${s.venue.isNotEmpty ? ' · ${s.venue}' : ''}',
                    ],
                    text: 'Mi pasaporte de conciertos: ${l.length} conciertos, $bands bandas. Con RockPlay IA.'),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Compartir'),
              ),
              const SizedBox(height: 8),
              for (final s in l)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
                    border: Border.all(color: context.palette.amber.withValues(alpha: 0.5)),
                  ),
                  child: Row(children: [
                    Icon(Icons.approval_rounded, color: context.palette.amber, size: 32),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.band, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(
                          [_pretty(s.date), s.venue, s.city].where((e) => e.isNotEmpty).join(' · '),
                          style: TextStyle(color: context.palette.textDim),
                        ),
                        if (s.songs > 0 || s.points >= 0)
                          Text(
                            [
                              if (s.songs > 0) '${s.songs} canciones',
                              if (s.points >= 0) 'quiniela: ${s.points} pts',
                            ].join(' · '),
                            style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption),
                          ),
                      ]),
                    ),
                  ]),
                ),
            ],
          );
        },
      ),
    );
  }
}
