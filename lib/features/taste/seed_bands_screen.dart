import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import 'seed_bands_viewmodel.dart';

/// «Elige tus bandas»: con 3 o más, Tu mix funciona desde el primer día
/// (antes, sin historial, terminaba en un aviso sin salida).
class SeedBandsScreen extends ConsumerStatefulWidget {
  const SeedBandsScreen({super.key});

  /// Abre la pantalla; true si se guardaron bandas.
  static Future<bool> open(BuildContext context) async {
    final r = await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => const SeedBandsScreen()));
    return r == true;
  }

  @override
  ConsumerState<SeedBandsScreen> createState() => _SeedBandsScreenState();
}

class _SeedBandsScreenState extends ConsumerState<SeedBandsScreen> {
  final _ctl = TextEditingController();

  SeedBandsViewModel get _vm => ref.read(seedBandsViewModelProvider.notifier);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _addCustom() {
    if (_vm.addCustom(_ctl.text)) _ctl.clear();
  }

  Future<void> _save() async {
    await _vm.save();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(seedBandsViewModelProvider);
    final repo = ref.read(seedRepositoryProvider);
    Widget chip(String a) => FilterChip(
          label: Text(a),
          selected: s.selected.contains(a),
          onSelected: (v) => _vm.toggle(a, v),
        );
    return Scaffold(
      appBar: AppBar(title: Text(repo.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          Text(
            'Marca al menos ${SeedState.min}. Con ellas armo Tu mix y tus recomendaciones '
            'desde hoy; después aprendo de lo que escuchas.',
            style: TextStyle(color: context.palette.textDim, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctl,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addCustom(),
            decoration: InputDecoration(
              labelText: repo.otherLabel,
              suffixIcon: IconButton(
                tooltip: 'Agregar',
                icon: const Icon(Icons.add_rounded),
                onPressed: _addCustom,
              ),
            ),
          ),
          if (s.custom.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final a in s.custom) chip(a),
            ]),
          ],
          for (final g in _vm.groups) ...[
            const SizedBox(height: 16),
            Text(g.title,
                style: context.type.oswald(16).copyWith(color: AppColors.text)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final a in g.artists) chip(a),
            ]),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: s.left > 0 ? null : _save,
            child: Text(s.button),
          ),
        ),
      ),
    );
  }
}
