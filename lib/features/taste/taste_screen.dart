import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/section_header.dart';
import 'taste_viewmodel.dart';
import '../../widgets/state_views.dart';

/// «Mi gusto musical»: lo que te gusta y lo que no, con tus palabras, y lo
/// que la app aprendió de lo que escuchas. Lo usa el asistente.
class TasteScreen extends ConsumerStatefulWidget {
  const TasteScreen({super.key});

  @override
  ConsumerState<TasteScreen> createState() => _TasteScreenState();
}

class _TasteScreenState extends ConsumerState<TasteScreen> {
  final TextEditingController _about = TextEditingController();
  final TextEditingController _avoid = TextEditingController();
  bool _filled = false;

  @override
  void dispose() {
    _about.dispose();
    _avoid.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(tasteViewModelProvider.notifier)
        .save(_about.text, _avoid.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guardado. El asistente lo tendrá en cuenta.')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dim = TextStyle(color: context.palette.textDim, height: 1.45);
    final data = ref.watch(tasteViewModelProvider).value;
    final max = ref.read(tasteViewModelProvider.notifier).maxText;
    // Los textos guardados se ponen una sola vez (luego son del usuario).
    if (data != null && !_filled) {
      _filled = true;
      _about.text = data.about;
      _avoid.text = data.avoid;
    }
    return Scaffold(
      appBar: AppBar(title: AppTitle('Mi gusto musical')),
      body: data == null
          ? const SkeletonList()
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Text(
                    'Escríbelo con tus palabras. El asistente lo usa en cada '
                    'lista que te arma. Se guarda solo en este teléfono.',
                    style: dim),
                const SizedBox(height: 16),
                TextField(
                  controller: _about,
                  maxLines: 4,
                  minLines: 2,
                  maxLength: max,
                  decoration: const InputDecoration(
                    labelText: 'Lo que me gusta',
                    hintText:
                        'Ej.: rock en español de los 90, guitarras con '
                        'distorsión, voces femeninas, letras que cuenten historias',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _avoid,
                  maxLines: 3,
                  minLines: 2,
                  maxLength: max,
                  decoration: const InputDecoration(
                    labelText: 'Lo que no quiero oír',
                    hintText: 'Ej.: baladas lentas, metal extremo, versiones en vivo',
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Lo que aprendí de lo que escuchas',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (!data.learn)
                  Text(
                      'Está apagado «Aprender de lo que escucho» (Claves del '
                      'asistente). Solo se usa lo que escribas arriba.',
                      style: dim)
                else if (data.longTerm.isEmpty)
                  Text('Todavía no hay suficientes escuchas.', style: dim)
                else ...[
                  Text('Tus artistas del último año, lo más reciente pesa más:',
                      style: dim),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final a in data.longTerm) Chip(label: Text(a))
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(onPressed: _save, child: const Text('Guardar')),
              ],
            ),
    );
  }
}
