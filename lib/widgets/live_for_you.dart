import 'package:flutter/material.dart';

import '../features/prep/prep_screen.dart';
import '../services/concert_service.dart';
import '../services/radar_service.dart';
import '../theme/app_theme.dart';
import '../services/app_log.dart';

/// El concierto que ya se muestra arriba (para no repetirlo más abajo).
final ValueNotifier<Concert?> liveForYouShown = ValueNotifier<Concert?>(null);

/// «En vivo para ti»: arriba en Inicio cuando una de tus bandas toca en los
/// próximos 14 días (antes los conciertos quedaban al final de la página).
class LiveForYou extends StatefulWidget {
  const LiveForYou({super.key});

  @override
  State<LiveForYou> createState() => _LiveForYouState();
}

class _LiveForYouState extends State<LiveForYou> {
  Concert? _c;
  int _days = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  Future<void> _find() async {
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      for (final m in await RadarService.instance.matches()) {
        final d = m.$1.date;
        if (d == null) continue;
        final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
        if (days >= 0 && days <= 14) {
          if (mounted) {
            setState(() {
              _c = m.$1;
              _days = days;
            });
          }
          liveForYouShown.value = m.$1;
          return;
        }
      }
    } catch (e) { AppLog.w('live_for_you', e); }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return const SizedBox.shrink();
    final when = _days == 0 ? 'hoy' : _days == 1 ? 'mañana' : 'en $_days días';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Material(
        color: context.palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          side: BorderSide(color: context.palette.amberLine),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => PrepScreen(band: c.band, concert: c))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(Icons.local_fire_department_rounded,
                  color: context.palette.amber, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('EN VIVO PARA TI',
                          style: context.type.overline.copyWith(color: context.palette.amber)),
                      const SizedBox(height: 2),
                      Text('${c.band} toca $when',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: AppType.bodyLg)),
                      Text(
                          '${[c.venue, c.city].where((e) => e.isNotEmpty).join(' · ')}'
                              ' · Llégala sabiendo',
                          style: TextStyle(color: context.palette.textDim)),
                    ]),
              ),
              Icon(Icons.chevron_right_rounded, color: context.palette.textDim),
            ]),
          ),
        ),
      ),
    );
  }
}
