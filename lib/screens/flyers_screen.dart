import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/flyer_inbox.dart';
import '../services/habit_reminders.dart';
import '../theme/app_theme.dart';

String _fmtDate(DateTime? d) {
  if (d == null) return 'Sin fecha';
  const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// Llega un texto compartido: se lee y se confirma antes de guardarlo.
class FlyerConfirmScreen extends StatefulWidget {
  final String text;
  /// Foto del flyer: se lee el texto en el teléfono antes de entender los datos.
  final String? imagePath;
  const FlyerConfirmScreen({super.key, required this.text, this.imagePath});

  @override
  State<FlyerConfirmScreen> createState() => _FlyerConfirmScreenState();
}

class _FlyerConfirmScreenState extends State<FlyerConfirmScreen> {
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
    var t = widget.text;
    final img = widget.imagePath;
    if (img != null) t = await FlyerInbox.readImage(img);
    _text = t;
    if (t.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    await FlyerInbox.parse(t).then((f) {
      if (!mounted) return;
      setState(() {
        _band.text = f.band;
        _venue.text = f.venue;
        _city.text = f.city;
        _time.text = f.time;
        _date = f.date;
        _loading = false;
      });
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
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    if (_band.text.trim().isEmpty) return;
    await FlyerInbox.add(Flyer(
      band: _band.text.trim(),
      venue: _venue.text.trim(),
      city: _city.text.trim(),
      time: _time.text.trim(),
      date: _date,
      raw: _text,
    ));
    await HabitReminders.schedule();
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
              if (widget.imagePath != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(File(widget.imagePath!), height: 180, fit: BoxFit.cover,
                      cacheHeight: 540, semanticLabel: 'Flyer'),
                ),
              const SizedBox(height: 8),
              Text(
                  _text.isEmpty
                      ? 'No pude leer texto en la foto. Escribe los datos:'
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
                title: Text(_fmtDate(_date)),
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
class FlyersScreen extends StatefulWidget {
  const FlyersScreen({super.key});

  @override
  State<FlyersScreen> createState() => _FlyersScreenState();
}

class _FlyersScreenState extends State<FlyersScreen> {
  List<Flyer>? _l;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await FlyerInbox.upcoming();
    if (mounted) setState(() => _l = l);
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    return Scaffold(
      appBar: AppBar(title: const Text('Buzón de flyers')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(
                  'En Instagram, WhatsApp o el navegador, comparte el flyer (foto o texto) y elige «RockPlay IA». La foto se lee en tu teléfono, sin internet. Queda aquí y te aviso la víspera.',
                  style: TextStyle(color: context.palette.textDim, height: 1.4)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final r = await FilePicker.platform.pickFiles(type: FileType.image);
                  final p = r?.files.single.path;
                  if (p == null || !context.mounted) return;
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => FlyerConfirmScreen(text: '', imagePath: p)));
                  await _load();
                },
                icon: const Icon(Icons.photo_camera_back_outlined),
                label: const Text('Agregar desde una foto del flyer'),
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
                        [_fmtDate(f.date), if (f.time.isNotEmpty) f.time, if (f.venue.isNotEmpty) f.venue, if (f.city.isNotEmpty) f.city]
                            .join(' · '),
                        style: TextStyle(color: context.palette.textDim)),
                    trailing: IconButton(
                      tooltip: 'Borrar',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        await FlyerInbox.remove(f);
                        await HabitReminders.schedule(); // quita su aviso
                        await _load();
                      },
                    ),
                  ),
                ),
            ]),
    );
  }
}
