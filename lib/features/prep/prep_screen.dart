import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../live/passport_screen.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/card_share.dart';
import '../../widgets/dispose_with.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../ai_keys/ai_keys_screen.dart';
import 'prep_viewmodel.dart';
import '../../theme/swatch.dart';

/// «Prepárate»: el setlist probable de la banda (setlist.fm) para llegar al
/// concierto sabiéndote las canciones, con la cuenta regresiva.
class PrepScreen extends ConsumerStatefulWidget {
  final String band;
  final Concert? concert;
  const PrepScreen({super.key, required this.band, this.concert});

  @override
  ConsumerState<PrepScreen> createState() => _PrepScreenState();
}

class _PrepScreenState extends ConsumerState<PrepScreen> {
  PrepArgs get _args => PrepArgs(widget.band,
      date: widget.concert?.date,
      city: widget.concert?.city ?? '',
      venue: widget.concert?.venue ?? '',
      time: widget.concert?.time ?? '');
  PrepViewModel get _vm => ref.read(prepViewModelProvider(_args).notifier);
  PrepState get _st => ref.read(prepViewModelProvider(_args));
  SetlistResult? get _r => _st.result;
  bool get _loading => _st.loading;
  Set<String> get _known => _st.known;
  SetlistBet? get _bet => _st.bet;
  BetScore? get _score => _st.score;
  List<String>? get _actual => _st.actual;
  bool get _checking => _st.checking;
  bool get _stamped => _st.stamped;
  List<(String, SetlistBet)> get _friends => _st.friends;

  DateTime? get _date => widget.concert?.date;

  /// Días hasta el concierto (negativo si ya pasó; null sin fecha).
  int? get _days => PrepViewModel.daysUntil(_date, DateTime.now());

  Future<void> _load() => _vm.load();

  Future<void> _toggleKnown(String title) => _vm.toggleKnown(title);

  /// La quiniela: primera canción, última y 5 que crees que van a sonar.
  Future<void> _makeBet() async {
    final songs = [for (final s in _r?.songs ?? <SetlistSong>[]) s.title];
    final d = _date;
    if (songs.isEmpty || d == null) return;
    var opener = _bet?.opener ?? songs.first;
    var closer = _bet?.closer ?? songs.last;
    if (!songs.contains(opener)) opener = songs.first;
    if (!songs.contains(closer)) closer = songs.last;
    final picks = {...?_bet?.picks.where(songs.contains)};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mi quiniela del setlist',
                    style: context.type.oswald(20).copyWith(color: AppColors.text)),
                const SizedBox(height: 4),
                Text('Primera acertada: 3 puntos. Última: 3. Cada elegida que suene: 1.',
                    style: TextStyle(color: context.palette.textDim)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: opener,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Abre con'),
                  items: [
                    for (final s in songs)
                      DropdownMenuItem(value: s, child: Text(s))
                  ],
                  onChanged: (v) => set(() => opener = v ?? opener),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: closer,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Cierra con'),
                  items: [
                    for (final s in songs)
                      DropdownMenuItem(value: s, child: Text(s))
                  ],
                  onChanged: (v) => set(() => closer = v ?? closer),
                ),
                const SizedBox(height: 12),
                Text('Elige hasta 5 que van a sonar (${picks.length}/5)',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final s in songs)
                    FilterChip(
                      label: Text(s),
                      selected: picks.contains(s),
                      onSelected: (v) => set(() {
                        if (v && picks.length < 5) {
                          picks.add(s);
                        } else {
                          picks.remove(s);
                        }
                      }),
                    ),
                ]),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Guardar mi quiniela'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    await _vm.saveBet(opener, closer, picks.toList());
  }

  /// Después del concierto: setlist real y puntaje.
  Future<void> _check() => _vm.check();

  Future<void> _stamp() async {
    if (widget.concert == null) return;
    if (!await _vm.stamp() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sellado en tu pasaporte de conciertos')));
  }

  void _shareScore() {
    final s = _score;
    if (s == null) return;
    showCardShare(context,
        kicker: 'Mi quiniela del setlist',
        title: '${widget.band}: ${s.points} puntos',
        lines: [
          '${s.opener ? '✓' : '✗'} Primera canción',
          '${s.closer ? '✓' : '✗'} Última canción',
          '${s.hits} de ${_bet?.picks.length ?? 0} elegidas sonaron',
          if (_friends.isNotEmpty) 'Ranking: ${_vm.ranking().map((e) => '${e.$1} ${e.$2}').join(' · ')}',
        ],
        text: 'Mi quiniela de ${widget.band}: ${s.points} puntos. Hecho con RockPlay IA.');
  }

  /// Tu quiniela como tarjeta + código para que un amigo la cargue.
  Future<void> _shareBet() async {
    final b = _bet;
    if (b == null) return;
    final name = await _askName();
    if (name == null || !mounted) return;
    final code = _vm.betCode(name);
    await showCardShare(context,
        kicker: 'Mi quiniela · ${widget.band}',
        title: 'Abre con «${b.opener}»',
        lines: [
          'Cierra con «${b.closer}»',
          for (final p in b.picks) '• $p',
        ],
        code: 'en el mensaje',
        text: 'Mi quiniela para ${widget.band}. Mantén presionado este mensaje, '
            'toca Compartir y elige RockPlay IA (o pégalo en Prepárate › '
            'Quiniela de un amigo) y comparamos puntos: $code');
  }

  Future<String?> _askName() async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (d) => DisposeWith([c], child: AlertDialog(
        title: const Text('¿Con qué nombre te ven tus amigos?'),
        content: TextField(controller: c, autofocus: true, maxLength: 20),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(d, c.text.trim().isEmpty ? 'Yo' : c.text.trim()),
              child: const Text('Listo')),
        ],
      )),
    );
    return r;
  }

  Future<void> _addFriend() async {
    final d = _date;
    if (d == null) return;
    final c = TextEditingController();
    // Si copiaste el mensaje del amigo, ya viene pegado.
    try {
      final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
      if (clip.contains('RP1.')) c.text = clip;
    } catch (_) {
      // Portapapeles no disponible: se pega a mano.
    }
    if (!mounted) return;
    final code = await showDialog<String>(
      context: context,
      builder: (dc) => DisposeWith([c], child: AlertDialog(
        title: const Text('Quiniela de un amigo'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Pega el mensaje o el código (RP1.…)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dc, c.text), child: const Text('Agregar')),
        ],
      )),
    );
    if (code == null || !mounted) return;
    if (!await _vm.addFriend(code) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ese código no es válido.')));
    }
  }

  List<(String, int)> _ranking() => _vm.ranking();

  String _countdown() => PrepViewModel.countdown(
      widget.concert?.date, widget.concert?.time ?? '', DateTime.now());

  @override
  Widget build(BuildContext context) {
    ref.watch(prepViewModelProvider(_args));
    final r = _r;
    final cd = _countdown();
    return Scaffold(
      appBar: AppBar(title: AppTitle('Prepárate'), actions: [
        IconButton(
          tooltip: 'Mi pasaporte de conciertos',
          icon: const Icon(Icons.badge_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const PassportScreen())),
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 32),
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: context.palette.cards.first),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SETLIST PROBABLE', style: context.type.overlineOnAccent),
                const SizedBox(height: 6),
                Text(widget.band,
                    style: context.type.oswald(AppType.display)),
                if (cd.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(cd,
                      style: const TextStyle(
                          fontSize: AppType.body, fontWeight: FontWeight.w800)),
                ],
                if (widget.concert != null)
                  Text(
                      [widget.concert!.venue, widget.concert!.city]
                          .where((e) => e.isNotEmpty)
                          .join(' · '),
                      style: const TextStyle(color: Swatch.onArt)),
                const SizedBox(height: 14),
                if (r != null && r.songs.isNotEmpty)
                  AppButton.primary(
                    // El día del concierto: el setlist en orden, camino al toque.
                    label: _days == 0 ? 'Camino al toque' : 'Reproducir la previa',
                    icon: Icons.play_arrow_rounded,
                    onColor: true,
                    onPressed: () => playSongs(context,
                        _vm.songs(), 0),
                  ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (r == null || r.error == 'sin clave')
            _msg(
                'Para armar el setlist probable necesito una clave gratis de setlist.fm.',
                action: 'Poner la clave',
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const AiSettingsScreen()));
                  unawaited(_load());
                })
          else if (r.error.isNotEmpty)
            _msg('No pude consultar setlist.fm (${r.error}).',
                action: 'Reintentar', onTap: _load)
          else if (r.songs.isEmpty)
            _msg('setlist.fm no tiene conciertos recientes de ${widget.band}.')
          else ...[
            _progress(r),
            ..._nightCards(r),
            SectionTitle('Según sus últimos ${r.shows} conciertos'),
            for (var i = 0; i < r.songs.length; i++)
              ListTile(
                leading: SizedBox(
                  width: 28,
                  child: Text('${i + 1}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: context.palette.textDim, fontWeight: FontWeight.w800)),
                ),
                title: Text(r.songs[i].title,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${r.songs[i].times} de ${r.shows}',
                    style: TextStyle(color: context.palette.textDim)),
                trailing: IconButton(
                  tooltip: _known.contains(r.songs[i].title.toLowerCase())
                      ? 'Me la sé (quitar)'
                      : 'Marcar: me la sé',
                  icon: Icon(
                      _known.contains(r.songs[i].title.toLowerCase())
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: _known.contains(r.songs[i].title.toLowerCase())
                          ? context.palette.amber
                          : context.palette.textFaint),
                  onPressed: () => _toggleKnown(r.songs[i].title),
                ),
                onTap: () => playSongs(context,
                    _vm.songs(), i),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text('Datos de setlist.fm. El concierto real puede cambiar.',
                  style: TextStyle(
                      color: context.palette.textFaint, fontSize: AppType.caption)),
            ),
          ],
        ],
      ),
    );
  }

  /// «Llégala sabiendo»: cuántas del setlist ya te sabes.
  Widget _progress(SetlistResult r) {
    final n = r.songs
        .where((s) => _known.contains(s.title.toLowerCase()))
        .length;
    final total = r.songs.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Llégala sabiendo: te sabes $n de $total',
            style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Semantics(
          label: 'Te sabes $n de $total canciones',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : n / total,
              minHeight: 8,
              color: context.palette.amber,
              backgroundColor: context.palette.surfaceHigh,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text('Cuentan las que escuchaste 2 veces o marcaste con ✓.',
            style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
      ]),
    );
  }

  /// Quiniela antes; puntaje y sello después.
  List<Widget> _nightCards(SetlistResult r) {
    final days = _days;
    if (days == null) return const [];
    final out = <Widget>[];
    if (days >= 0) {
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _makeBet,
          icon: const Icon(Icons.casino_outlined),
          label: Text(_bet == null ? 'Hacer mi quiniela del setlist' : 'Cambiar mi quiniela'),
        ),
      ));
      if (_bet != null) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Text(
              'Abre con «${_bet!.opener}», cierra con «${_bet!.closer}» · ${_bet!.picks.length} elegidas',
              style: TextStyle(color: context.palette.textDim)),
        ));
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
          child: Wrap(spacing: 4, children: [
            TextButton.icon(
                onPressed: _shareBet,
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Retar a un amigo')),
            TextButton.icon(
                onPressed: _addFriend,
                icon: const Icon(Icons.group_add_rounded, size: 18),
                label: Text(_friends.isEmpty
                    ? 'Quiniela de un amigo'
                    : 'Amigos: ${_friends.length}')),
          ]),
        ));
      }
    }
    if (days <= 0) {
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _checking ? null : _check,
            icon: _checking
                ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.fact_check_outlined),
            label: const Text('¿Cómo me fue? Ver el setlist real'),
          ),
          if (_actual != null && _actual!.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('setlist.fm todavía no tiene el setlist de esa noche. Prueba mañana.',
                  style: TextStyle(color: context.palette.textDim)),
            ),
          if (_score != null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_score!.points} puntos',
                    style: context.type.oswald(28).copyWith(color: context.palette.amber)),
                Text(
                    '${_score!.opener ? '✓' : '✗'} Primera · ${_score!.closer ? '✓' : '✗'} Última · '
                    '${_score!.hits} de ${_bet!.picks.length} elegidas',
                    style: TextStyle(color: AppColors.text)),
                if (_friends.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final e in _ranking())
                    Text('${e.$1}: ${e.$2} pts',
                        style: TextStyle(
                            color: e.$1 == 'Tú' ? context.palette.amber : context.palette.textDim,
                            fontWeight: e.$1 == 'Tú' ? FontWeight.w800 : FontWeight.w400)),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                    onPressed: _shareScore,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Compartir mi resultado')),
              ]),
            ),
          if (_actual != null && _actual!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Así sonó (${_actual!.length} canciones):',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            for (var i = 0; i < _actual!.length; i++)
              Text('${i + 1}. ${_actual![i]}',
                  style: TextStyle(color: context.palette.textDim, height: 1.5)),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _stamped ? null : _stamp,
            icon: Icon(_stamped ? Icons.verified_rounded : Icons.approval_outlined),
            label: Text(_stamped ? 'Ya está en tu pasaporte' : 'Fui: sellar en mi pasaporte'),
          ),
        ]),
      ));
    }
    return out;
  }

  Widget _msg(String text, {String? action, VoidCallback? onTap}) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.palette.textDim, height: 1.4)),
          if (action != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onTap, child: Text(action)),
          ],
        ]),
      );
}
