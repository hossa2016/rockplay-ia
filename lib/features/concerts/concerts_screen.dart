import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_routes.dart';
import '../../data/repositories/concert_repository.dart';
import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/section_header.dart';
import 'concerts_viewmodel.dart';
import '../../widgets/dispose_with.dart';
import '../../widgets/liquid_glass.dart';

/// Cuadrito con mes y día.
class ConcertDateBox extends StatelessWidget {
  final DateTime? date;
  final double size;
  const ConcertDateBox({super.key, required this.date, this.size = 54});

  @override
  Widget build(BuildContext context) {
    // Clásico y Amplificador: fecha con borde perforado, como un boleto.
    final ticket = !context.look.minimal;
    return CustomPaint(
      foregroundPainter: ticket ? _TicketEdge(context.palette.bg) : null,
      child: Container(
      width: size,
      height: size * 1.15,
      decoration: BoxDecoration(
        color: glassFill(context, context.palette.surfaceWarm),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
      ),
      child: date == null
          ? Center(
              child: Text('POR\nCONF.',
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.linear(1.0),
                  style: TextStyle(
                      fontSize: AppType.micro,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: context.palette.redSoft)),
            )
          : Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(kMonthsShort[date!.month - 1].toUpperCase(),
              textScaler: const TextScaler.linear(1.0),
              style: TextStyle(
                  fontSize: AppType.caption,
                  fontWeight: FontWeight.w800,
                  color: context.palette.redSoft)),
          Text('${date!.day}',
              textScaler: const TextScaler.linear(1.0),
              style: TextStyle(
                  fontSize: AppType.title, fontFamily: context.type.head, fontVariations: [FontVariation('wght', 700)], fontWeight: FontWeight.w700, height: 1.1)),
        ],
      ),
    ));
  }
}

/// Borde perforado a la derecha y dos muescas, como un boleto.
class _TicketEdge extends CustomPainter {
  final Color bg;
  const _TicketEdge(this.bg);

  @override
  void paint(Canvas canvas, Size s) {
    final hole = Paint()..color = bg;
    canvas.drawCircle(Offset(s.width, 0), 5, hole);
    canvas.drawCircle(Offset(s.width, s.height), 5, hole);
    final dot = Paint()..color = bg.withValues(alpha: 0.9);
    for (var y = 9.0; y < s.height - 8; y += 6) {
      canvas.drawCircle(Offset(s.width - 1, y), 1.2, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _TicketEdge old) => old.bg != bg;
}

const String concertTbd = 'Lugar por confirmar';

/// Estilo del lugar: atenuado y en cursiva si está por confirmar.
TextStyle concertPlaceStyle(BuildContext context, String place, TextStyle base) =>
    place == concertTbd || place.endsWith('lugar por confirmar')
        ? base.copyWith(color: context.palette.textFaint, fontStyle: FontStyle.italic)
        : base;

String concertPlace(Concert c) {
  String f(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áà]'), 'a')
      .replaceAll(RegExp('[éè]'), 'e')
      .replaceAll(RegExp('[íì]'), 'i')
      .replaceAll(RegExp('[óò]'), 'o')
      .replaceAll(RegExp('[úù]'), 'u');
  final v = c.venue.trim(), city = concertCity(c);
  if (v.isEmpty && city.isEmpty) return concertTbd;
  // Ciudad sin lugar: «Bogotá · lugar por confirmar».
  if (v.isEmpty) return '$city · lugar por confirmar';
  // Toque sin cartel: el título ya es el lugar; solo la ciudad.
  if (v.isNotEmpty && f(v) == f(c.band.trim())) return city.isEmpty ? '' : city;
  // La ciudad no se repite si ya va en el nombre del lugar.
  if (v.isNotEmpty && city.isNotEmpty && f(v).contains(f(city))) return v;
  return [v, city].where((e) => e.isNotEmpty).join(' · ');
}

Future<void> openConcertLink(BuildContext context, String url) async {
  final ok = url.isNotEmpty &&
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace')));
  }
}

/// Lista completa. Al tocar "Escuchar banda" se cierra devolviendo el
/// nombre de la banda para buscarla.
///
/// Solo dibuja: los filtros y las acciones están en [ConcertsViewModel] y
/// lo ya calculado (lista filtrada, textos) en [concertsViewProvider].
class ConcertsScreen extends ConsumerWidget {
  const ConcertsScreen({super.key, this.focusBand});

  /// Abre la pantalla mostrando solo los conciertos de esa banda (el aviso
  /// de Inicio «The Strokes en Bogotá» lleva directo a ese concierto).
  final String? focusBand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(concertsViewProvider(focusBand));
    final vm = ref.read(concertsViewModelProvider(focusBand).notifier);
    final f = v.filters;
    final list = v.list;
    return GlassPage(child: Scaffold(
      backgroundColor: glassOn(context) ? Colors.transparent : context.palette.bg,
      appBar: AppBar(
        backgroundColor: glassOn(context) ? Colors.transparent : context.palette.bg,
        title: const AppTitle('Conciertos'),
        actions: [
          IconButton(
            tooltip: 'Mi pasaporte de conciertos',
            icon: const Icon(Icons.badge_outlined),
            onPressed: () => context.router.open<void>(RoutePath.passport),
          ),
          IconButton(
            tooltip: 'Mis bares',
            onPressed: () => _editBars(context, ref, vm),
            icon: const Icon(Icons.local_bar_rounded),
          ),
          IconButton(
            tooltip: 'Buscar de nuevo',
            onPressed: v.loading ? null : vm.refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(children: [
              if (v.loading) ...[
                const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text('${v.status} · próximos 12 meses',
                    style: TextStyle(
                        fontSize: AppType.caption,
                        fontWeight: FontWeight.w600,
                        color: context.palette.textFaint)),
              ),
            ]),
          ),
          if (f.focus != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: InputChip(
                label: Text('Solo ${f.focus}'),
                onDeleted: vm.clearFocus,
                deleteButtonTooltipMessage: 'Ver todos',
              ),
            )
          else ...[
            if (v.showGenres) _genreChips(f.genre, vm.setGenre),
            _cityChips(context, f.city, vm.setCity),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        v.emptyText,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.palette.textDim),
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      for (var i = 0; i < list.length; i++) ...[
                        if (i == 0 ||
                            ConcertsLogic.group(list[i]) !=
                                ConcertsLogic.group(list[i - 1]))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
                            child: Text(ConcertsLogic.group(list[i]),
                                style: TextStyle(
                                    fontSize: AppType.caption,
                                    letterSpacing: 1.5,
                                    fontWeight: FontWeight.w700,
                                    color: context.palette.amber)),
                          ),
                        _ConcertCard(concert: list[i], mine: v.mineOf(list[i])),
                      ],
                      if (v.log.isNotEmpty)
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text('Detalles de la última búsqueda',
                              style: TextStyle(
                                  fontSize: AppType.label,
                                  color: context.palette.textDim)),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: SelectableText(v.log,
                                  style: TextStyle(
                                      fontSize: AppType.caption,
                                      height: 1.5,
                                      color: context.palette.textFaint)),
                            ),
                          ],
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Datos buscados en internet con IA. Confirma la fecha en la fuente antes de comprar.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: AppType.caption,
                              color: context.palette.textFaint),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    ));
  }

  static Widget _genreChips(String selected, void Function(String) onPick) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final g in ConcertsLogic.genres)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(g),
                selected: selected == g,
                onSelected: (_) => onPick(g),
              ),
            ),
        ],
      ),
    );
  }

  static Widget _cityChips(BuildContext context, String selected, void Function(String) onPick) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final c in ConcertsLogic.cities)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(c == ConcertsLogic.mine
                    ? modeProfileOf(context).yourArtists
                    : c),
                selected: selected == c,
                showCheckmark: false,
                selectedColor: context.palette.redBtn,
                backgroundColor: context.palette.surface,
                side: BorderSide(color: context.palette.outline),
                labelStyle: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selected == c ? Colors.white : context.palette.textDim),
                onSelected: (_) => onPick(c),
              ),
            ),
        ],
      ),
    );
  }

  static Future<void> _editBars(
      BuildContext context, WidgetRef ref, ConcertsViewModel vm) async {
    final ctrl =
        TextEditingController(text: ref.read(concertRepositoryProvider).bars.join('\n'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => DisposeWith([ctrl], child: AlertDialog(
        title: Text(byModeOf(context, 'Mis bares de rock', 'Mis bares con música en vivo')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Uno por línea: nombre del bar y su @usuario de Instagram '
                '(o el enlace del perfil).\n'
                'Ejemplo: ${modeProfileOf(context).exampleBar}\n'
                'Con el @usuario y el token de Apify, la app lee sus flyers.',
                style: TextStyle(color: context.palette.textDim, fontSize: AppType.label)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              minLines: 4,
              maxLines: 10,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Nombre del bar @usuario'),
            ),
          ],
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar y buscar')),
        ],
      )),
    );
    final text = ctrl.text;
    if (ok != true) return;
    await vm.saveBars(text);
  }
}

/// Tarjeta de un concierto. [mine] es tu banda en ese concierto, si hay.
class _ConcertCard extends StatelessWidget {
  const _ConcertCard({required this.concert, required this.mine});

  final Concert concert;
  final String? mine;

  Future<void> _calendar(BuildContext context) async {
    final repo = ProviderScope.containerOf(context, listen: false).read(concertRepositoryProvider);
    final ok = await repo.addToCalendar(concert);
    if (ok || !context.mounted) return;
    await openConcertLink(context, repo.calendarUri(concert).toString());
  }

  void _prep(BuildContext context, String band) {
    context.router.openPrep(band, concert);
  }

  @override
  Widget build(BuildContext context) {
    final c = concert;
    final hasTickets = Concert.safeTicket(c.tickets).isNotEmpty;
    final (title, tour) = ConcertsLogic.tourSplit(c.title);
    final place = concertPlace(c);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: glassFill(context, context.palette.surface),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: glassEdge(context, context.palette.outline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConcertDateBox(date: c.date),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // «The Strokes (Reality Awaits South America 2026)»: la
                  // gira va en una línea aparte, más pequeña.
                  Text(title,
                      style: const TextStyle(
                          fontSize: AppType.bodyLg, fontWeight: FontWeight.w800)),
                  if (tour.isNotEmpty)
                    Text(tour,
                        style: TextStyle(
                            fontSize: AppType.label,
                            fontStyle: FontStyle.italic,
                            color: context.palette.textDim)),
                  if (c.lineupUnknown)
                    Text('Cartel por anunciar',
                        style: TextStyle(
                            fontSize: AppType.label, color: context.palette.textDim)),
                  if (c.genre.isNotEmpty)
                    Text(c.genre.toUpperCase(),
                        style: TextStyle(
                            fontSize: AppType.caption,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w800,
                            color: context.palette.amber)),
                  if (place.isNotEmpty)
                    Text(place,
                        style: concertPlaceStyle(context,
                            place,
                            TextStyle(
                                fontSize: AppType.bodySm,
                                fontWeight: FontWeight.w600,
                                color: context.palette.textDim))),
                  // «Por confirmar» ya lo dicen la sección y la caja de la
                  // fecha; solo se muestra si hay algo más («Marzo 2027»).
                  if (c.date == null &&
                      c.when.trim().isNotEmpty &&
                      !RegExp(r'confirmar|tbd|tba', caseSensitive: false)
                          .hasMatch(c.when))
                    Text('Fecha: ${c.when}',
                        style: TextStyle(
                            fontSize: AppType.label,
                            fontWeight: FontWeight.w700,
                            color: context.palette.amber))
                  else if (c.time.isNotEmpty)
                    Text(c.time,
                        style: const TextStyle(
                            fontSize: AppType.label, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            // Para conciertos que no son de tus bandas, Calendario y
            // Prepárate van en un ⋮ (tarjeta más liviana).
            if (!c.lineupUnknown && mine == null)
              PopupMenuButton<String>(
                tooltip: 'Más opciones',
                icon: Icon(Icons.more_vert_rounded, color: context.palette.textDim),
                onSelected: (v) {
                  if (v == 'cal') {
                    unawaited(_calendar(context));
                  } else {
                    _prep(context, ConcertsLogic.bandQuery(c.band));
                  }
                },
                itemBuilder: (_) => [
                  if (c.date != null)
                    const PopupMenuItem(value: 'cal', child: Text('Añadir al calendario')),
                  const PopupMenuItem(value: 'prep', child: Text('Prepárate (setlist)')),
                ],
              ),
          ]),
          const SizedBox(height: 12),
          // Radar: una de tus bandas → cuenta regresiva, calendario y previa.
          if (mine != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.radar_rounded, size: 18, color: context.palette.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    [modeProfileOf(context).oneOfYours, ConcertsLogic.daysTo(c.date)]
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    style: TextStyle(
                        color: context.palette.amber,
                        fontWeight: FontWeight.w800,
                        fontSize: AppType.label)),
              ),
            ]),
          ],
          const SizedBox(height: 8),
          if (!c.lineupUnknown && mine != null)
            Row(children: [
              if (c.date != null) Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Calendario', maxLines: 1)),
                  // Sin fecha exacta no se crea un evento «hoy».
                  onPressed: () => _calendar(context),
                ),
              ),
              if (c.date != null) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  icon: const Icon(Icons.queue_music_rounded, size: 18),
                  label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Prepárate', maxLines: 1)),
                  onPressed: () => _prep(context, mine!),
                ),
              ),
            ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: context.palette.redBtn),
                onPressed: () => openConcertLink(
                    context, hasTickets ? c.tickets : c.ticketSearchUrl),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(hasTickets ? 'Boletas · ${Uri.parse(c.tickets).host.replaceFirst('www.', '')}' : 'Buscar boletas', maxLines: 1)),
              ),
            ),
            const SizedBox(width: 8),
            if (!c.lineupUnknown) Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () =>
                    Navigator.of(context).pop(ConcertsLogic.bandQuery(c.band)),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text('Escuchar ${modeProfileOf(context).artist}', maxLines: 1)),
              ),
            ),
          ]),
          if (c.source.isNotEmpty && c.source != c.tickets) ...[
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 48),
                  foregroundColor: context.palette.textFaint),
              onPressed: () => openConcertLink(context, c.source),
              child: Text('Fuente: ${Uri.tryParse(c.source)?.host ?? c.source}',
                  style: const TextStyle(fontSize: AppType.caption)),
            ),
          ],
        ],
      ),
    );
  }
}
