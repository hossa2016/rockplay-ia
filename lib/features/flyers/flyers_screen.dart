import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import 'flyers_viewmodel.dart';

/// Llega un texto compartido: se lee y se confirma antes de guardarlo.
class FlyerConfirmScreen extends ConsumerStatefulWidget {
  final String text;
  const FlyerConfirmScreen({super.key, required this.text});

  @override
  ConsumerState<FlyerConfirmScreen> createState() => _FlyerConfirmScreenState();
}

class _FlyerConfirmScreenState extends ConsumerState<FlyerConfirmScreen> {
  final _band = TextEditingController();
  final _venue = TextEditingController();
  final _city = TextEditingController();
  final _time = TextEditingController();
  DateTime? _date;
  bool _loading = true;
  String _text = '';

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final t = widget.text;
    _text = t;
    if (t.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    final f = await ref.read(flyerRepositoryProvider).parse(t);
    if (!mounted) return;
    setState(() {
      _band.text = f.band;
      _venue.text = f.venue;
      _city.text = f.city;
      _time.text = f.time;
      _date = f.date;
      _loading = false;
    });
  }

  @override
  void dispose() {
    for (final c in [_band, _venue, _city, _time]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = ref.read(flyerRepositoryProvider).now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    final f = FlyerLogic.build(
        band: _band.text,
        venue: _venue.text,
        city: _city.text,
        time: _time.text,
        date: _date,
        raw: _text);
    if (f == null) return;
    await ref.read(flyerRepositoryProvider).add(f);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Guardado en tu buzón de flyers. Te aviso la víspera.')));
    Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const FlyersScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo flyer')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(semanticsLabel: 'Leyendo el texto'))
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(
                  _text.isEmpty
                      ? 'Escribe los datos del concierto:'
                      : 'Revisa los datos antes de guardar:',
                  style: TextStyle(color: context.palette.textDim)),
              const SizedBox(height: 12),
              TextField(controller: _band, decoration: const InputDecoration(labelText: 'Banda o evento')),
              TextField(controller: _venue, decoration: const InputDecoration(labelText: 'Lugar')),
              TextField(controller: _city, decoration: const InputDecoration(labelText: 'Ciudad')),
              TextField(controller: _time, decoration: const InputDecoration(labelText: 'Hora')),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_rounded),
                title: Text(FlyerLogic.date(_date)),
                trailing: TextButton(onPressed: _pickDate, child: const Text('Cambiar')),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Guardar en mi agenda'),
              ),
              const SizedBox(height: 20),
              Text('Texto recibido', style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
              const SizedBox(height: 4),
              Text(_text, maxLines: 12, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.palette.textDim)),
            ]),
    );
  }
}

/// Lista de flyers guardados.
class FlyersScreen extends ConsumerWidget {
  const FlyersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(flyersProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Buzón de flyers')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(
                  'En Instagram, WhatsApp o el navegador, comparte el texto del flyer y elige «RockPlay IA». Queda aquí y te aviso la víspera.',
                  style: TextStyle(color: context.palette.textDim, height: 1.4)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const FlyerConfirmScreen(text: '')));
                  ref.invalidate(flyersProvider);
                },
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Escribir un flyer a mano'),
              ),
              const SizedBox(height: 12),
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Todavía no hay flyers guardados.'),
                ),
              for (final f in l)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.confirmation_number_outlined),
                    title: Text(f.band, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        FlyerLogic.subtitle(f),
                        style: TextStyle(color: context.palette.textDim)),
                    trailing: IconButton(
                      tooltip: 'Borrar',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        await ref.read(flyerRepositoryProvider).remove(f);
                        ref.invalidate(flyersProvider);
                      },
                    ),
                  ),
                ),
            ]),
    );
  }
}
