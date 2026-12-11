import 'package:flutter/material.dart';

import 'live_for_you.dart';

import '../features/concerts/concerts_screen.dart';
import '../screens/prep_screen.dart';
import '../services/radar_service.dart';
import '../services/station_voice.dart';
import '../services/concert_service.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';
import '../services/app_log.dart';

/// Tarjeta de Inicio con los próximos conciertos. Al tocarla abre la lista
/// completa. [onListen] recibe la banda cuando eliges «Escuchar banda».
class ConcertsCard extends StatefulWidget {
  final ValueChanged<String> onListen;
  const ConcertsCard({super.key, required this.onListen});

  @override
  State<ConcertsCard> createState() => _ConcertsCardState();
}

class _ConcertsCardState extends State<ConcertsCard> {
  /// Modo Previa: un concierto de tus bandas en los próximos 7 días.
  Concert? _soon;

  @override
  void initState() {
    super.initState();
    ConcertService.instance.ensureLoaded();
    _findSoon();
  }

  Future<void> _findSoon() async {
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      for (final m in await RadarService.instance.matches()) {
        final d = m.$1.date;
        if (d == null) continue;
        final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
        if (days >= 0 && days <= 7) {
          if (mounted) setState(() => _soon = m.$1);
          return;
        }
      }
    } catch (e) { AppLog.w('concerts_card', e); }
  }

  Widget _previa(Concert c) {
    final now = DateTime.now();
    final d = c.date!;
    final days = DateTime(d.year, d.month, d.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    final when = days == 0 ? 'hoy' : days == 1 ? 'mañana' : 'en $days días';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Material(
        color: context.palette.amberTint,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
        child: InkWell(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => PrepScreen(band: c.band, concert: c))),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(Icons.local_fire_department_rounded, color: context.palette.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Llégala sabiendo: ${c.band} toca $when',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              Icon(Icons.chevron_right_rounded, color: context.palette.textDim),
            ]),
          ),
        ),
      ),
    );
  }

  bool _narrating = false;

  /// El locutor narra los conciertos de los próximos 4 días y después pone
  /// una canción de cada banda.
  Future<void> _listenAgenda() async {
    setState(() => _narrating = true);
    try {
      final text = await StationVoice.weekend();
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
            content: Text(text), duration: const Duration(seconds: 8)));
      }
    } catch (e) { AppLog.w('concerts_card', e); }
    if (mounted) setState(() => _narrating = false);
  }

  Future<void> _open() async {
    final band = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(builder: (_) => const ConcertsScreen()));
    if (band != null && band.isNotEmpty && mounted) widget.onListen(band);
  }

  /// Toques de un bar que aún no publica quién toca, en una sola fila.
  Widget _venueRow(_Venue v) {
    final c = v.items.first;
    final days = v.items
        .where((e) => e.date != null)
        .map((e) => e.date!.day)
        .toSet()
        .toList()
      ..sort();
    const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    final when = days.isEmpty || c.date == null
        ? ''
        : '${days.length == 1 ? days.first : '${days.sublist(0, days.length - 1).join(', ')} y ${days.last}'} ${m[c.date!.month - 1]}';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: Row(children: [
        ConcertDateBox(date: c.date, size: 46),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: AppType.body, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(
                  [c.city, when, 'Cartel por anunciar']
                      .where((e) => e.isNotEmpty)
                      .join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: AppType.label,
                      fontWeight: FontWeight.w600,
                      color: context.palette.textDim)),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _row(Concert c) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: Row(children: [
        ConcertDateBox(date: c.date, size: 46),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: AppType.body, fontWeight: FontWeight.w800)),
              if (isTribute(c))
                Text('TRIBUTO',
                    style: TextStyle(
                        fontSize: AppType.caption,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w800,
                        color: context.palette.amber)),
              if (concertPlace(c).isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(concertPlace(c),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: concertPlaceStyle(context,
                        concertPlace(c),
                        TextStyle(
                            fontSize: AppType.label,
                            fontWeight: FontWeight.w600,
                            color: context.palette.textDim))),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ConcertService.instance.state, liveForYouShown]),
      builder: (context, _) {
        final s = ConcertService.instance.state.value;
        final top = liveForYouShown.value;
        bool shownAbove(Concert c) =>
            top != null && c.band == top.band && c.date == top.date;
        // Primero los que dicen quién toca; los toques sin cartel del mismo
        // bar se juntan en una sola fila.
        // Las bandas reales antes que los tributos («Tributo a Queen»).
        final named = [
          ...s.items.where((c) => !c.lineupUnknown && !isTribute(c) && !shownAbove(c)),
          ...s.items.where((c) => !c.lineupUnknown && isTribute(c) && !shownAbove(c)),
        ];
        final unknown = s.items.where((c) => c.lineupUnknown).toList();
        // Solo el próximo: la tarjeta es un avance, la lista completa está
        // en «Ver todos» (Inicio queda más corto).
        final items = named.take(1).toList();
        _Venue? venueRow;
        if (items.isEmpty && unknown.isNotEmpty) {
          final v = unknown.first.venue;
          final same = unknown.where((c) => c.venue == v).toList();
          venueRow = _Venue(same);
        }
        String? msg;
        if (items.isEmpty && venueRow == null) {
          if (s.loading) {
            msg = byMode('Buscando conciertos de rock en Colombia…', 'Buscando conciertos en Colombia…');
          } else if (s.noKey) {
            msg =
                'Para ver conciertos, pon tu clave gratis en Ajustes → Inteligencia artificial.';
          } else if (s.error != null) {
            msg = s.error;
          } else {
            msg = 'No se encontraron conciertos en los próximos 12 meses.';
          }
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
          child: Material(
            color: context.palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.xl)),
              side: BorderSide(color: context.palette.borderAccent),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _open,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.xl, AppSpace.lg, AppSpace.md, AppSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.confirmation_number_outlined,
                          color: context.palette.amber, size: 20),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text('PRÓXIMOS CONCIERTOS',
                            style: context.type.overline),
                      ),
                      if (s.loading)
                        const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                      else
                        Icon(Icons.chevron_right_rounded,
                            color: context.palette.textDim),
                    ]),
                    if (msg != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.md),
                        child: Text(msg,
                            style: TextStyle(
                                fontSize: AppType.bodySm,
                                height: 1.35,
                                color: context.palette.textDim)),
                      )
                    else
                    ...[
                      // Si «En vivo para ti» ya lo muestra arriba, no se repite.
                      if (_soon != null && !shownAbove(_soon!)) _previa(_soon!),
                      for (final c in items) _row(c),
                      if (venueRow != null) _venueRow(venueRow),
                      const SizedBox(height: AppSpace.sm),
                      // Emisora personal: el locutor cuenta la agenda.
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48)),
                        onPressed: _narrating ? null : _listenAgenda,
                        icon: _narrating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.record_voice_over_rounded,
                                size: 18),
                        label: const Text('Oír la agenda del finde',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    const SizedBox(height: AppSpace.md),
                    // «Ver todos ›» se ve como enlace; la fecha, aparte.
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpace.md,
                      runSpacing: 4,
                      children: [
                        Text(
                            items.isEmpty && venueRow == null
                                ? 'Ver todos y tus bares ›'
                                : 'Ver todos ›',
                            style: const TextStyle(
                                fontSize: AppType.label,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textBody)),
                        if (items.isNotEmpty || venueRow != null)
                          Text(concertsUpdatedLabel(s.updatedAt),
                              style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: context.palette.textDim)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Venue {
  final List<Concert> items;
  _Venue(this.items);
}
