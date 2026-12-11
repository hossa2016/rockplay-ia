import 'package:flutter/material.dart';

import '../services/mix_service.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';

/// «Elige tus bandas»: con 3 o más, Tu mix funciona desde el primer día
/// (antes, sin historial, terminaba en un aviso sin salida).
class SeedBandsScreen extends StatefulWidget {
  const SeedBandsScreen({super.key});

  /// Abre la pantalla; true si se guardaron bandas.
  static Future<bool> open(BuildContext context) async {
    final r = await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => const SeedBandsScreen()));
    return r == true;
  }

  @override
  State<SeedBandsScreen> createState() => _SeedBandsScreenState();
}

class _SeedBandsScreenState extends State<SeedBandsScreen> {
  final Set<String> _sel = {};
  final List<String> _custom = [];
  final _ctl = TextEditingController();
  static const _min = 3;

  @override
  void initState() {
    super.initState();
    MixService.seedArtists().then((v) {
      if (!mounted) return;
      final known = {
        for (final g in MixService.genre) ...g.artists.take(8)
      };
      setState(() {
        _sel.addAll(v);
        _custom.addAll(v.where((a) => !known.contains(a)));
      });
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _addCustom() {
    final t = _ctl.text.trim();
    if (t.isEmpty) return;
    setState(() {
      if (!_custom.contains(t)) _custom.add(t);
      _sel.add(t);
      _ctl.clear();
    });
  }

  Future<void> _save() async {
    await MixService.setSeedArtists(_sel.toList());
    if (mounted) Navigator.of(context).pop(true);
  }

  Widget _chip(String a) => FilterChip(
        label: Text(a),
        selected: _sel.contains(a),
        onSelected: (v) => setState(() => v ? _sel.add(a) : _sel.remove(a)),
      );

  @override
  Widget build(BuildContext context) {
    final left = _min - _sel.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(MusicModeService.profile.chooseArtists),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          Text(
            'Marca al menos $_min. Con ellas armo Tu mix y tus recomendaciones '
            'desde hoy; después aprendo de lo que escuchas.',
            style: TextStyle(color: context.palette.textDim, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctl,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addCustom(),
            decoration: InputDecoration(
              labelText: MusicModeService.profile.otherArtist,
              suffixIcon: IconButton(
                tooltip: 'Agregar',
                icon: const Icon(Icons.add_rounded),
                onPressed: _addCustom,
              ),
            ),
          ),
          if (_custom.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final a in _custom) _chip(a),
            ]),
          ],
          for (final g in MixService.genre) ...[
            const SizedBox(height: 16),
            Text(g.title,
                style: context.type.oswald(16).copyWith(color: AppColors.text)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final a in g.artists.take(8)) _chip(a),
            ]),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: left > 0 ? null : _save,
            child: Text(left > 0
                ? 'Elige $left más'
                : 'Listo (${_sel.length})'),
          ),
        ),
      ),
    );
  }
}
