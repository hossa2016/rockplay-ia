import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_routes.dart';
import '../../data/repositories/mode_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dispose_with.dart';
import '../../widgets/rock_decor.dart';
import '../../widgets/scroll_sheet.dart';
import '../../widgets/section_header.dart';
import '../../theme/swatch.dart';

ModeRepository _m(BuildContext c) =>
    ProviderScope.containerOf(c, listen: false).read(modeRepositoryProvider);

/// Primera vez: «¿Qué vas a escuchar?». Decide cómo opera la app.
class ModePickScreen extends StatefulWidget {
  const ModePickScreen({super.key});

  @override
  State<ModePickScreen> createState() => _ModePickScreenState();
}

class _ModePickScreenState extends State<ModePickScreen> {
  MusicMode _pick = MusicMode.rock;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Swatch.nightBg,
      body: SafeArea(
        child: Dense(
          max: 1.2,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            children: [
              Row(children: [
                // El ícono sigue lo que marcas (antes salía siempre Pulso).
                _pick == MusicMode.rock
                    ? const _RockBadge(size: 36)
                    : const _PulseBadge(size: 36),
                const SizedBox(width: 10),
                const Text('Te damos la bienvenida',
                    style: TextStyle(
                        fontFamily: 'SpaceGrotesk',
                        fontSize: AppType.subhead,
                        fontWeight: FontWeight.w700,
                        fontVariations: [FontVariation('wght', 700)])),
              ]),
              const SizedBox(height: 28),
              const Text('¿Qué vas a escuchar?',
                  style: TextStyle(
                      fontFamily: 'SpaceGrotesk',
                      fontSize: 34,
                      height: 1.08,
                      fontWeight: FontWeight.w700,
                      fontVariations: [FontVariation('wght', 700)])),
              const SizedBox(height: 8),
              const Text(
                  'La app se adapta: géneros, mixes, asistente, conciertos, colores y textos. Puedes cambiarlo cuando quieras en Ajustes.',
                  style: TextStyle(
                      fontSize: AppType.body, height: 1.45, color: Swatch.nightText)),
              const SizedBox(height: 22),
              ModeOption(
                mode: MusicMode.rock,
                selected: _pick == MusicMode.rock,
                onTap: () => setState(() => _pick = MusicMode.rock),
              ),
              const SizedBox(height: 12),
              ModeOption(
                mode: MusicMode.general,
                selected: _pick == MusicMode.general,
                onTap: () => setState(() => _pick = MusicMode.general),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 56,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _pick == MusicMode.rock
                        ? Swatch.rockRed
                        : Swatch.pulseViolet,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _m(context).set(_pick),
                  child: const Text('Continuar',
                      style: TextStyle(fontSize: AppType.bodyLg)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de un modo, con sus propios colores (no los del tema actual).
class ModeOption extends StatelessWidget {
  final MusicMode mode;
  final bool selected;
  final VoidCallback onTap;
  const ModeOption(
      {super.key,
      required this.mode,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final rock = mode == MusicMode.rock;
    final ring = rock ? Swatch.rockAmber : Swatch.pulseLilac;
    final chips = rock
        ? const ['Grunge', 'Heavy metal', 'Rock en español']
        : const ['Pop', 'Salsa', 'Reguetón', 'Vallenato', 'Rock'];
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Swatch.nightCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          side: BorderSide(
              color: selected ? ring : Swatch.nightLine,
              width: selected ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  rock ? const _RockBadge(size: 56) : const _PulseBadge(size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(rock ? 'SOLO ROCK' : 'Todos los géneros',
                            style: TextStyle(
                                fontFamily: rock ? 'Oswald' : 'SpaceGrotesk',
                                fontSize: AppType.title,
                                letterSpacing: rock ? 0.5 : -0.2,
                                fontWeight: FontWeight.w700,
                                fontVariations: const [
                                  FontVariation('wght', 700)
                                ])),
                        const SizedBox(height: 2),
                        Text(
                            rock
                                ? 'RockPlay como la conoces: rock, metal, punk y más'
                                : 'Pulso: pop, salsa, urbano, vallenato, electrónica y más',
                            style: const TextStyle(
                                fontSize: AppType.label,
                                height: 1.35,
                                color: Swatch.nightText)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: selected ? ring : Swatch.nightMuted,
                          width: 2),
                    ),
                    alignment: Alignment.center,
                    child: selected
                        ? Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle, color: ring))
                        : null,
                  ),
                ]),
                const SizedBox(height: 14),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final c in chips)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Swatch.nightChip,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Swatch.nightLine),
                      ),
                      child: Text(c,
                          style: const TextStyle(
                              fontSize: AppType.caption, fontWeight: FontWeight.w600)),
                    ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RockBadge extends StatelessWidget {
  final double size;
  const _RockBadge({required this.size});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Swatch.rockRed, Swatch.rockRedDeep]),
        ),
        child: Icon(Icons.bolt_rounded,
            color: Swatch.rockAmber, size: size * 0.55),
      );
}

class _PulseBadge extends StatelessWidget {
  final double size;
  const _PulseBadge({required this.size});
  @override
  Widget build(BuildContext context) => PulseLogo(size: size);
}

/// Ajustes → Modo de música, con vista previa de cada modo.
class MusicModeScreen extends StatelessWidget {
  const MusicModeScreen({super.key});

  Widget _preview(BuildContext context, MusicMode m, bool active) {
    final rock = m == MusicMode.rock;
    final font = rock ? 'Oswald' : 'SpaceGrotesk';
    return Expanded(
      child: Column(children: [
        Container(
          height: 150,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            // Fondo del estilo elegido (Amplificador, Minimal o Clásico).
            color: context.look.amp
                ? Swatch.ampBg
                : context.look.minimal
                    ? Swatch.minimalBg
                    : (rock ? Swatch.rockBg : Swatch.nightBg),
            borderRadius: BorderRadius.circular(context.look.r(14)),
            border: Border.all(
                color: active
                    ? (rock ? Swatch.rockAmber : Swatch.pulseLilac)
                    : Swatch.nightLineSoft,
                width: active ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rock ? 'ROCKPLAY' : 'Pulso',
                  style: TextStyle(
                      fontFamily: font,
                      fontSize: AppType.micro,
                      fontWeight: FontWeight.w700,
                      fontVariations: const [FontVariation('wght', 700)])),
              const SizedBox(height: 8),
              Text(rock ? 'ARRANCA\nCON RIFFS' : 'Empieza con\nlo tuyo',
                  maxLines: 2,
                  style: TextStyle(
                      fontFamily: font,
                      fontSize: AppType.bodyLg,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      fontVariations: const [FontVariation('wght', 700)])),
              const SizedBox(height: 10),
              Container(
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(
                      colors: rock
                          ? const [Swatch.rockRedCard, Swatch.rockMaroon]
                          : const [Swatch.pulseVioletBright, Swatch.pulseCyan]),
                ),
              ),
              const SizedBox(height: 8),
              FractionallySizedBox(
                widthFactor: 0.7,
                child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(4))),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
            active ? 'Activo · ${rock ? 'Rock' : 'Todos'}' : (rock ? 'Rock' : 'Todos'),
            style: TextStyle(
                fontSize: AppType.caption,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                color: active ? context.palette.redText : context.palette.textDim)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MusicMode>(
      valueListenable: _m(context).mode,
      builder: (context, mode, _) => Scaffold(
        appBar: AppBar(title: AppTitle('Modo de música')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Dense(
              child: SegmentedButton<MusicMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: MusicMode.rock, label: Text('Solo rock')),
                  ButtonSegment(
                      value: MusicMode.general,
                      label: Text('Todos los géneros')),
                ],
                selected: {mode},
                onSelectionChanged: (s) => _confirm(context, s.first),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              _preview(context, MusicMode.rock, mode == MusicMode.rock),
              const SizedBox(width: 10),
              _preview(context, MusicMode.general, mode == MusicMode.general),
            ]),
            const SizedBox(height: 14),
            Text(
                'Al cambiar se ajustan los géneros, mixes, asistente, conciertos, ecualizador, tono del despertador y colores. Cada modo guarda su propio historial, escuchas y favoritas; tus listas son de los dos.',
                style: TextStyle(
                    fontSize: AppType.label, height: 1.45, color: context.palette.textDim)),
            if (mode == MusicMode.general) ...[
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text('EN MODO TODOS LOS GÉNEROS', style: context.type.overline),
              ),
              _card(context, [
                ValueListenableBuilder<List<String>>(
                  valueListenable: _m(context).favGenres,
                  builder: (context, g, _) => _row(context,
                      'Géneros favoritos',
                      g.isEmpty ? 'Ninguno' : g.join(', '),
                      () => _pickGenres(context)),
                ),
                _row(context, 'Conciertos', 'Filtra por tus géneros en la pantalla de conciertos',
                    () => context.router.openConcerts()),
                ValueListenableBuilder<String>(
                  valueListenable: _m(context).brand,
                  builder: (context, b, _) => _row(context, 'Nombre en pantalla', b,
                      () => _editText(context, 'Nombre en pantalla', b,
                          _m(context).setBrand)),
                ),
              ]),
            ],
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text('SALUDO', style: context.type.overline),
            ),
            _card(context, [
              ValueListenableBuilder<String>(
                valueListenable: _m(context).userName,
                builder: (context, n, _) => _row(context,
                    'Tu nombre',
                    n.isEmpty ? 'Sin nombre (solo «Buenos días»)' : n,
                    () => _editText(context, 'Tu nombre', n,
                        _m(context).setUserName)),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> rows) => Container(
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          border: Border.all(color: context.palette.outline),
        ),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 16, endIndent: 16, color: context.palette.outline),
            rows[i],
          ],
        ]),
      );

  Widget _row(BuildContext context, String t, String sub, VoidCallback onTap) => ListTile(
        minVerticalPadding: 12,
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: context.palette.textDim)),
        trailing: Icon(Icons.chevron_right_rounded, color: context.palette.textDim),
        onTap: onTap,
      );

  Future<void> _pickGenres(BuildContext context) async {
    final sel = List<String>.of(_m(context).favGenres.value);
    await showScrollSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Géneros favoritos', style: context.type.oswald(AppType.titleSm)),
                const SizedBox(height: 6),
                Text('Van primero en Inicio y en «Mis géneros».',
                    style: TextStyle(color: context.palette.textDim)),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final g in _m(context).allGenres)
                    FilterChip(
                      label: Text(g),
                      selected: sel.contains(g),
                      onSelected: (v) => set(() => v ? sel.add(g) : sel.remove(g)),
                    ),
                ]),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () {
                      _m(context).setGenres(sel);
                      Navigator.pop(c);
                    },
                    child: const Text('Guardar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editText(BuildContext context, String title, String value,
      Future<void> Function(String) save) async {
    final ctrl = TextEditingController(text: value);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => DisposeWith([ctrl], child: AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Guardar')),
        ],
      )),
    );
    if (ok == true) await save(ctrl.text);
  }

  Future<void> _confirm(BuildContext context, MusicMode m) async {
    final repo = _m(context);
    if (m == repo.mode.value) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(m == MusicMode.general
            ? '¿Cambiar a Todos los géneros?'
            : '¿Volver a Solo rock?'),
        content: Text(
            'La app se recarga con los nuevos colores y géneros y vuelve a Inicio. La música que suena no se detiene.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Cambiar')),
        ],
      ),
    );
    if (ok == true) await repo.set(m);
  }
}
