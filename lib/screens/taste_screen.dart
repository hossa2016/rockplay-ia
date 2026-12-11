import 'package:flutter/material.dart';

import '../services/ai_settings.dart';
import '../services/taste_profile.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';

/// «Mi gusto musical»: lo que te gusta y lo que no, con tus palabras, y lo
/// que la app aprendió de lo que escuchas. Lo usa el asistente.
class TasteScreen extends StatefulWidget {
  const TasteScreen({super.key});

  @override
  State<TasteScreen> createState() => _TasteScreenState();
}

class _TasteScreenState extends State<TasteScreen> {
  final TextEditingController _about = TextEditingController();
  final TextEditingController _avoid = TextEditingController();
  List<String> _long = const [];
  bool _learn = true;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final t = TasteProfile.instance;
    await t.load();
    await AiSettings.instance.load();
    _about.text = t.about;
    _avoid.text = t.avoid;
    _learn = AiSettings.instance.learn;
    final l = _learn ? await t.longTerm() : const <String>[];
    if (!mounted) return;
    setState(() {
      _long = l;
      _ready = true;
    });
  }

  @override
  void dispose() {
    _about.dispose();
    _avoid.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await TasteProfile.instance.setText(about: _about.text, avoid: _avoid.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Guardado. El asistente lo tendrá en cuenta.')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dim = TextStyle(color: context.palette.textDim, height: 1.45);
    return Scaffold(
      appBar: AppBar(title: AppTitle('Mi gusto musical')),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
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
                  maxLength: TasteProfile.maxText,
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
                  maxLength: TasteProfile.maxText,
                  decoration: const InputDecoration(
                    labelText: 'Lo que no quiero oír',
                    hintText: 'Ej.: baladas lentas, metal extremo, versiones en vivo',
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Lo que aprendí de lo que escuchas',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (!_learn)
                  Text(
                      'Está apagado «Aprender de lo que escucho» (Claves del '
                      'asistente). Solo se usa lo que escribas arriba.',
                      style: dim)
                else if (_long.isEmpty)
                  Text('Todavía no hay suficientes escuchas.', style: dim)
                else ...[
                  Text('Tus artistas del último año, lo más reciente pesa más:',
                      style: dim),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final a in _long) Chip(label: Text(a))],
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(onPressed: _save, child: const Text('Guardar')),
              ],
            ),
    );
  }
}
