import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/ai_settings.dart';
import '../services/app_log.dart';
import '../services/concert_service.dart';
import '../services/key_share.dart';
import '../services/share_service.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';

/// Muestra tus claves del asistente como un QR cifrado, para que un amigo
/// las cargue en su teléfono sin tener que crear cuentas.
class KeyShareSendScreen extends StatefulWidget {
  const KeyShareSendScreen({super.key});

  @override
  State<KeyShareSendScreen> createState() => _KeyShareSendScreenState();
}

class _KeyShareSendScreenState extends State<KeyShareSendScreen> {
  static const MethodChannel _win = MethodChannel('rockplay/capture');
  final String _pin = KeyShare.newPin();
  Map<String, String> _all = const {};
  final Set<String> _sel = {};
  String? _code;
  bool _empty = false;
  int _gen = 0;

  Map<String, String> get _keys =>
      {for (final e in _all.entries) if (_sel.contains(e.key)) e.key: e.value};

  @override
  void initState() {
    super.initState();
    // Sin capturas ni miniatura en Recientes mientras se ve el QR y la clave.
    _secure(true);
    _load();
  }

  @override
  void dispose() {
    _secure(false);
    super.dispose();
  }

  Future<void> _secure(bool on) async {
    try {
      await _win.invokeMethod<bool>('secure', {'on': on});
    } catch (e) {
      AppLog.w('key_share', e);
    }
  }

  Future<void> _load() async {
    await AiSettings.instance.load();
    _all = KeyShare.currentKeys();
    if (_all.isEmpty) {
      if (mounted) setState(() => _empty = true);
      return;
    }
    // Las de pago (AudD, Apify, Tavily) quedan desmarcadas.
    _sel.addAll(_all.keys.where((k) => !KeyShare.paid.contains(k)));
    if (_sel.isEmpty) _sel.addAll(_all.keys);
    await _make();
  }

  Future<void> _make() async {
    final g = ++_gen;
    if (!mounted) return;
    setState(() => _code = null);
    if (_sel.isEmpty) return;
    final c = await KeyShare.pack(_keys, _pin);
    if (mounted && g == _gen) setState(() => _code = c);
  }

  void _toggle(String k, bool on) {
    if (on) {
      _sel.add(k);
    } else {
      _sel.remove(k);
    }
    _make();
  }

  Future<void> _sendText() async {
    final c = _code;
    if (c == null) return;
    await ShareService.text(
        'Claves de RockPlay IA. En la app: Ajustes › Claves del asistente › '
        'Recibir claves › Pegar código. La clave te la digo en persona o '
        'por otro medio (no por este chat).\n\n$c');
  }

  @override
  Widget build(BuildContext context) {
    final names = _keys.keys.map((k) => KeyShare.names[k] ?? k).join(', ');
    return Scaffold(
      appBar: AppBar(title: AppTitle('Compartir mis claves')),
      body: _empty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                  'Todavía no tienes claves guardadas. Pon al menos la de '
                  'Groq o Gemini y vuelve aquí.',
                  style: TextStyle(color: context.palette.textDim, height: 1.45)),
            )
          : _all.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    Text('Qué claves compartir',
                        style: TextStyle(color: context.palette.textDim)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final k in _all.keys)
                        FilterChip(
                          label: Text(
                              '${KeyShare.names[k] ?? k}${KeyShare.paid.contains(k) ? ' (de pago)' : ''}'),
                          selected: _sel.contains(k),
                          onSelected: (v) => _toggle(k, v),
                        ),
                    ]),
                    const SizedBox(height: 12),
                    if (_code == null)
                      Padding(
                        padding: const EdgeInsets.all(40),
                        child: Center(
                            child: _sel.isEmpty
                                ? Text('Marca al menos una.',
                                    style: TextStyle(color: context.palette.textDim))
                                : const CircularProgressIndicator()),
                      )
                    else ...[
                    Text(
                      'Tu amigo abre RockPlay IA › Ajustes › Claves del '
                      'asistente › «Recibir claves», escanea este código y '
                      'escribe la clave de abajo.',
                      style: TextStyle(color: context.palette.textDim, height: 1.45),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        color: Colors.white,
                        child: QrImageView(
                          data: _code!,
                          size: 260,
                          semanticsLabel: 'Código QR con tus claves cifradas',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Text('Clave para tu amigo',
                          style: TextStyle(color: context.palette.textDim)),
                    ),
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SelectableText(
                          KeyShare.showPin(_pin),
                          style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Díselo en voz alta o por SMS, NUNCA en el mismo chat '
                      'del código: sin esta clave el código no sirve. El código '
                      'vence en 24 horas, y cada vez que abres esta pantalla '
                      'sale un código y una clave nuevos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: context.palette.textDim,
                          fontSize: AppType.caption,
                          height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Text('Incluye: $names.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: context.palette.textDim,
                            fontSize: AppType.caption)),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _sendText,
                      icon: const Icon(Icons.send_rounded),
                      label: const Text('Enviar el código por WhatsApp'),
                    ),
                    const SizedBox(height: 16),
                    ],
                    Text(
                      'Ojo: tus amigos gastan del mismo cupo gratis diario de '
                      'Gemini y Groq. Si se agota, el asistente usa reglas '
                      'simples hasta el día siguiente.',
                      style: TextStyle(
                          color: context.palette.amber,
                          fontSize: AppType.caption,
                          height: 1.4),
                    ),
                  ],
                ),
    );
  }
}

/// Escanea el QR de un amigo (o pega su código) y guarda sus claves.
class KeyShareReceiveScreen extends StatefulWidget {
  const KeyShareReceiveScreen({super.key});

  @override
  State<KeyShareReceiveScreen> createState() => _KeyShareReceiveScreenState();
}

class _KeyShareReceiveScreenState extends State<KeyShareReceiveScreen> {
  final MobileScannerController _cam = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _busy = false;

  @override
  void dispose() {
    _cam.dispose();
    super.dispose();
  }

  Future<void> _got(String text) async {
    if (_busy) return;
    final code = KeyShare.find(text);
    if (code == null) return;
    _busy = true;
    try {
      await _cam.stop();
    } catch (e) {
      AppLog.w('key_share_screen', e);
    }
    if (!mounted) return;
    final ok = await KeyShareImport.run(context, code);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      _busy = false;
      try {
        await _cam.start();
      } catch (e) {
        AppLog.w('key_share_screen', e);
      }
    }
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text ?? '';
    if (KeyShare.find(t) == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No hay un código de claves copiado. Copia el '
              'mensaje completo que te enviaron.')));
      return;
    }
    await _got(t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: AppTitle('Recibir claves')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'Apunta la cámara al QR que te muestra tu amigo en «Compartir mis '
            'claves». Si te lo envió por WhatsApp, copia el mensaje y toca '
            '«Pegar código».',
            style: TextStyle(color: context.palette.textDim, height: 1.45),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 300,
              child: MobileScanner(
                controller: _cam,
                onDetect: (cap) {
                  for (final b in cap.barcodes) {
                    final v = b.rawValue;
                    if (v != null && KeyShare.find(v) != null) {
                      _got(v);
                      return;
                    }
                  }
                },
                errorBuilder: (context, error) => Container(
                  color: context.palette.surface,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    error.errorCode == MobileScannerErrorCode.permissionDenied
                        ? 'Sin permiso para la cámara. Puedes darlo en los '
                            'ajustes de Android, o usar «Pegar código».'
                        : 'No se pudo abrir la cámara. Usa «Pegar código».',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.palette.textDim),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste_rounded),
            label: const Text('Pegar código'),
          ),
        ],
      ),
    );
  }
}

/// Pide la clave corta, abre el código y guarda las claves.
class KeyShareImport {
  KeyShareImport._();

  /// true si se guardaron claves.
  static Future<bool> run(BuildContext context, String code) async {
    final m = ScaffoldMessenger.of(context);
    final pin = await _askPin(context);
    if (pin == null || pin.isEmpty) return false;
    m.showSnackBar(const SnackBar(content: Text('Abriendo el código…')));
    final keys = await KeyShare.unpack(code, pin);
    m.hideCurrentSnackBar();
    if (keys == null || keys.isEmpty) {
      m.showSnackBar(const SnackBar(
          content: Text('La clave no coincide con el código o el código ya '
              'venció (dura 24 horas). Revísalo con tu amigo.')));
      return false;
    }
    await AiSettings.instance.load();
    // Si ya tenías una clave propia, pregunta antes de reemplazarla.
    final mine = AiSettings.instance.keysMap();
    final clash = [
      for (final k in keys.keys)
        if ((mine[k] ?? '').isNotEmpty && mine[k] != keys[k])
          KeyShare.names[k] ?? k
    ];
    if (clash.isNotEmpty && context.mounted) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('¿Reemplazar tus claves?'),
          content: Text('Ya tienes clave propia de: ${clash.join(', ')}. '
              'Si sigues, se cambian por las de tu amigo.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Reemplazar')),
          ],
        ),
      );
      if (ok != true) return false;
    }
    await AiSettings.instance.restoreKeys(keys);
    if (keys.containsKey('ai_gemini_key') || keys.containsKey('ai_groq_key')) {
      await AiSettings.instance.markFromFriend(true);
    }
    // Claves de búsqueda (Tavily/Apify) compartidas: la agenda de
    // conciertos se actualiza con menos frecuencia para no gastar la cuota
    // de quien las compartió.
    if (keys.containsKey('ai_tavily_key') || keys.containsKey('ai_apify_key')) {
      await ConcertService.markSharedSearchKeys();
    }
    final names = keys.keys.map((k) => KeyShare.names[k] ?? k).join(', ');
    m.showSnackBar(SnackBar(content: Text('Claves guardadas: $names.')));
    return true;
  }

  static Future<String?> _askPin(BuildContext context) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clave de tu amigo'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'ABCD-EFGH-JKMN'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(c.text),
              child: const Text('Guardar claves')),
        ],
      ),
    ).whenComplete(() => WidgetsBinding.instance
        .addPostFrameCallback((_) => c.dispose()));
  }
}
