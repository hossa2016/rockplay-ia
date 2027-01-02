import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/friends_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';

/// «Con amigos»: la mezcla de gustos con % de afinidad y «Qué suena en la
/// banda». [code]: un código rpt1/rpb1 que llegó compartido por WhatsApp.
class FriendsScreen extends ConsumerStatefulWidget {
  final String code;
  const FriendsScreen({super.key, this.code = ''});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  FriendsRepository get _repo => ref.read(friendsRepositoryProvider);

  FriendTaste? _friend;
  Blend? _blend;
  bool _blending = false;

  List<BandNow> _now = const [];
  bool _loadingBand = false;
  String? _bandError;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    final c = widget.code;
    if (c.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openCode(c));
    }
    if (_repo.bandTopic.value != null) unawaited(_refreshBand());
    // Mientras la pantalla está abierta, se actualiza cada minuto.
    _poll = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_repo.bandTopic.value != null) unawaited(_refreshBand());
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<String?> _askName() async {
    final ctrl = TextEditingController(text: _repo.myName);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cómo te ven tus amigos?'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Tu nombre o apodo'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, ctrl.text.trim()),
              child: const Text('Listo')),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return null;
    await _repo.setName(name);
    return name;
  }

  // ── Mezcla ──────────────────────────────────────────────────────────

  Future<void> _shareTaste() async {
    final name = await _askName();
    if (name == null) return;
    await _repo.shareMyTaste(name);
  }

  Future<void> _pasteCode() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text ?? '';
    if (!mounted) return;
    if (_repo.tasteCode(t) == null && _repo.bandCode(t) == null) {
      _say('Copia primero el mensaje que te mandó tu amigo.');
      return;
    }
    await _openCode(t);
  }

  Future<void> _openCode(String text) async {
    final band = _repo.bandCode(text);
    if (band != null) {
      await _joinBand(band);
      return;
    }
    final code = _repo.tasteCode(text);
    final f = code == null ? null : _repo.openTaste(code);
    if (f == null) {
      _say('El código llegó cortado. Pide que te lo reenvíen.');
      return;
    }
    setState(() {
      _friend = f;
      _blending = true;
    });
    final b = await _repo.blendWith(f);
    if (mounted) {
      setState(() {
        _blend = b;
        _blending = false;
      });
    }
  }

  Future<void> _saveMix() async {
    final f = _friend, b = _blend;
    if (f == null || b == null || b.mix.isEmpty) return;
    final n = await _repo.saveList('Mezcla con ${f.name}', b.mix);
    if (mounted) _say('Lista «Mezcla con ${f.name}» con $n canciones.');
  }

  // ── La banda ────────────────────────────────────────────────────────

  Future<void> _createBand() async {
    final name = await _askName();
    if (name == null) return;
    await _repo.createBand(name);
    if (!mounted) return;
    setState(() {});
    await _repo.shareBand();
  }

  Future<void> _joinBand(String code) async {
    final name = await _askName();
    if (name == null) return;
    final ok = await _repo.joinBand(code, name);
    if (!mounted) return;
    _say(ok ? 'Ya estás en la banda.' : 'Ese código no sirve.');
    setState(() {});
    if (ok) await _refreshBand();
  }

  Future<void> _leaveBand() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Salir de la banda?'),
        content: const Text(
            'Dejas de ver lo que escuchan y ellos dejan de ver lo tuyo. Para volver necesitas que te reenvíen el código.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Salir')),
        ],
      ),
    );
    if (ok != true) return;
    await _repo.leaveBand();
    if (mounted) setState(() => _now = const []);
  }

  Future<void> _refreshBand() async {
    if (_loadingBand) return;
    setState(() {
      _loadingBand = true;
      _bandError = null;
    });
    try {
      final l = await _repo.bandNow();
      if (mounted) setState(() => _now = l);
    } catch (_) {
      if (mounted) setState(() => _bandError = 'No se pudo actualizar. Revisa la conexión.');
    } finally {
      if (mounted) setState(() => _loadingBand = false);
    }
  }

  static String _ago(DateTime t) {
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 2) return 'ahora';
    if (m < 60) return 'hace $m min';
    final h = m ~/ 60;
    return 'hace $h h';
  }

  // ── Pantalla ────────────────────────────────────────────────────────

  Widget _card(List<Widget> children) => Card(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      );

  Widget _blendCard() {
    final f = _friend, b = _blend;
    return _card([
      Text('Mezcla de gustos', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 6),
      Text(
          'Manda tu código a un amigo y pídele el suyo: sale qué tan parecido es su gusto y una lista con lo de los dos. Solo viajan tus artistas y canciones más oídos.',
          style: TextStyle(color: context.palette.textDim, fontSize: AppType.label)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
            onPressed: _shareTaste,
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('Mandar mi gusto')),
        OutlinedButton.icon(
            onPressed: _pasteCode,
            icon: const Icon(Icons.content_paste_rounded),
            label: const Text('Pegar el de un amigo')),
      ]),
      if (_blending) ...[
        const SizedBox(height: 16),
        const LinearProgressIndicator(),
      ],
      if (f != null && b != null) ...[
        const SizedBox(height: 20),
        Row(children: [
          Text('${b.affinity} %',
              style: Theme.of(context)
                  .textTheme
                  .displaySmall
                  ?.copyWith(color: context.palette.amber)),
          const SizedBox(width: 12),
          Expanded(
            child: Text('de afinidad con ${f.name}',
                style: Theme.of(context).textTheme.titleMedium),
          ),
        ]),
        if (b.shared.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('En común: ${b.shared.take(8).join(', ')}',
              style: TextStyle(color: context.palette.textDim)),
        ] else ...[
          const SizedBox(height: 8),
          Text('No tienen artistas en común: la mezcla es para descubrir.',
              style: TextStyle(color: context.palette.textDim)),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: b.mix.isEmpty
                  ? null
                  : () => playSongs(context, b.mix, 0,
                      source: 'Mezcla con ${f.name}'),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Oír la mezcla')),
          OutlinedButton.icon(
              onPressed: b.mix.isEmpty ? null : _saveMix,
              icon: const Icon(Icons.playlist_add_rounded),
              label: const Text('Guardar como lista')),
        ]),
      ],
    ]);
  }

  Widget _bandCard() {
    return ValueListenableBuilder<String?>(
      valueListenable: _repo.bandTopic,
      builder: (context, topic, _) {
        if (topic == null) {
          return _card([
            Text('Qué suena en la banda',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
                'Arma un grupo con tus amigos y vean qué está escuchando cada uno. Sin cuentas: el grupo es un código secreto que solo tiene quien lo recibe.',
                style: TextStyle(
                    color: context.palette.textDim, fontSize: AppType.label)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                  onPressed: _createBand,
                  icon: const Icon(Icons.group_add_rounded),
                  label: const Text('Armar la banda')),
              OutlinedButton.icon(
                  onPressed: _pasteCode,
                  icon: const Icon(Icons.content_paste_rounded),
                  label: const Text('Tengo un código')),
            ]),
          ]);
        }
        return _card([
          Row(children: [
            Expanded(
              child: Text('Qué suena en la banda',
                  style: Theme.of(context).textTheme.titleLarge),
            ),
            IconButton(
                tooltip: 'Actualizar',
                onPressed: _loadingBand ? null : _refreshBand,
                icon: const Icon(Icons.refresh_rounded)),
          ]),
          ValueListenableBuilder<bool>(
            valueListenable: _repo.bandOn,
            builder: (context, on, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: on,
              onChanged: (v) => _repo.setBandOn(v),
              title: const Text('Mostrar lo que escucho'),
              subtitle: Text(on
                  ? 'Tus amigos ven el artista y la canción.'
                  : 'Ves lo de ellos, pero no mandas lo tuyo.'),
            ),
          ),
          if (_loadingBand && _now.isEmpty) const LinearProgressIndicator(),
          if (_bandError != null)
            Text(_bandError!, style: TextStyle(color: context.palette.redSoft)),
          if (!_loadingBand && _bandError == null && _now.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Nadie ha puesto música en las últimas 6 horas.',
                  style: TextStyle(color: context.palette.textDim)),
            ),
          for (final n in _now)
            MusicCard(
              song: n.song,
              onTap: () => playSongs(context, [n.song], 0,
                  source: 'La banda · ${n.name}'),
              trailing: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text('${n.name}\n${_ago(n.at)}',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                        color: context.palette.textDim,
                        fontSize: AppType.caption)),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: _repo.shareBand,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Invitar')),
            TextButton(onPressed: _leaveBand, child: const Text('Salir')),
          ]),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return GlassPage(
      child: Scaffold(
        appBar: AppBar(title: AppTitle('Con amigos')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [_blendCard(), _bandCard()],
        ),
      ),
    );
  }
}

