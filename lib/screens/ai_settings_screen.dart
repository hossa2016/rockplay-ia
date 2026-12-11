import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/ai_client.dart';
import '../services/ai_settings.dart';
import '../services/key_tester.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../services/lastfm_service.dart';
import '../services/app_log.dart';
import 'key_share_screen.dart';
import '../widgets/dispose_with.dart';

/// Claves gratuitas de Groq y Gemini. Se guardan solo en este teléfono.
class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  final AiSettings _s = AiSettings.instance;
  final TextEditingController _groq = TextEditingController();
  final TextEditingController _gemini = TextEditingController();
  final TextEditingController _tavily = TextEditingController();
  final TextEditingController _setlist = TextEditingController();
  final TextEditingController _audd = TextEditingController();
  bool _hideAudd = true;
  bool _hideSetlist = true;
  final TextEditingController _apify = TextEditingController();
  final TextEditingController _groqModel = TextEditingController();
  final TextEditingController _geminiModel = TextEditingController();
  bool _hideGroq = true;
  bool _hideGemini = true;
  bool _hideTavily = true;
  bool _hideApify = true;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _s.load();
    _groq.text = _s.groqKey;
    _gemini.text = _s.geminiKey;
    _tavily.text = _s.tavilyKey;
    _setlist.text = _s.setlistKey;
    _audd.text = _s.auddKey;
    _apify.text = _s.apifyKey;
    _groqModel.text = _s.groqModel;
    _geminiModel.text = _s.geminiModel;
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _groq.dispose();
    _gemini.dispose();
    _tavily.dispose();
    _setlist.dispose();
    _audd.dispose();
    _apify.dispose();
    _groqModel.dispose();
    _geminiModel.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    // Escribiste una clave propia: ya no es la compartida de un amigo.
    if ((_gemini.text.isNotEmpty && _gemini.text != _s.geminiKey) ||
        (_groq.text.isNotEmpty && _groq.text != _s.groqKey)) {
      await _s.markFromFriend(false);
    }
    _s.groqKey = _groq.text;
    _s.geminiKey = _gemini.text;
    _s.tavilyKey = _tavily.text;
    _s.setlistKey = _setlist.text;
    _s.auddKey = _audd.text;
    _s.apifyKey = _apify.text;
    _s.groqModel = _groqModel.text;
    _s.geminiModel = _geminiModel.text;
    await _s.save();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Guardado en tu teléfono.')));
    Navigator.of(context).pop();
  }

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) { AppLog.w('ai_settings_screen', e); }
  }

  /// Tarjetas abiertas con «Cambiar».
  final Set<String> _open_ = <String>{};

  Future<void> _paste(TextEditingController c) async {
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final t = (d?.text ?? '').trim();
      if (t.isEmpty) return;
      setState(() => c.text = t);
    } catch (e) { AppLog.w('ai_settings_screen', e); }
  }

  /// Tarjeta de una clave: estado, pasos, abrir página, pegar y campo.
  /// Prueba la clave con una llamada mínima al servicio.
  Future<void> _probar(String name, String key) async {
    final m = ScaffoldMessenger.of(context);
    final n = name.toLowerCase();
    final service = n.startsWith('gemini')
        ? 'gemini'
        : n.startsWith('groq')
            ? 'groq'
            : n.startsWith('tavily')
                ? 'tavily'
                : n.startsWith('setlist')
                    ? 'setlist'
                    : n.startsWith('audd')
                        ? 'audd'
                        : 'apify';
    m.showSnackBar(SnackBar(content: Text('Probando $name…')));
    final err = await KeyTester.test(service, key);
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(err == null
              ? (service == 'audd'
                  ? '$name: el formato se ve bien. Para no gastar saldo, se comprueba de verdad la primera vez que reconozcas una canción.'
                  : '$name: funciona ✓')
              : '$name: $err')));
  }

  Widget _keyCard({
    required String name,
    required String subtitle,
    required String url,
    required String steps,
    required TextEditingController c,
    required bool hide,
    required VoidCallback toggle,
    required String hint,
  }) {
    final has = c.text.trim().isNotEmpty;
    // Clave ya puesta: una fila corta («✓ · Cambiar»). La tarjeta completa
    // solo aparece si falta o al tocar «Cambiar».
    if (has && !_open_.contains(name)) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
          border: Border.all(color: context.palette.outline),
        ),
        child: Row(children: [
          Icon(Icons.check_circle_rounded, color: context.palette.amber, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => _probar(name, c.text),
            child: const Text('Probar'),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => setState(() => _open_.add(name)),
            child: const Text('Cambiar'),
          ),
        ]),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: context.palette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: has
                      ? context.palette.amberTint
                      : context.palette.surfaceHigh,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(has ? 'Clave puesta' : 'Falta la clave',
                    style: TextStyle(
                        fontSize: AppType.caption,
                        fontWeight: FontWeight.w700,
                        color: has ? context.palette.amber : context.palette.textDim)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(subtitle,
              style: TextStyle(color: context.palette.textDim, fontSize: AppType.label)),
          const SizedBox(height: 12),
          Text(steps,
              style: const TextStyle(fontSize: AppType.label, height: 1.45)),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: OutlinedButton.icon(
              onPressed: () => _open(url),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Abrir la página'),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Pega aquí tu clave',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppType.label)),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            obscureText: hide,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              suffixIcon: IconButton(
                tooltip: hide ? 'Mostrar' : 'Ocultar',
                icon: Icon(hide
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
                onPressed: toggle,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: TextButton.icon(
              onPressed: () => _paste(c),
              icon: const Icon(Icons.content_paste_rounded, size: 18),
              label: const Text('Pegar clave'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _connectLastFm() async {
    final key = TextEditingController(), sec = TextEditingController(),
        user = TextEditingController(), pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => DisposeWith([key, sec, user, pass], child: AlertDialog(
        title: const Text('Conectar Last.fm'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
                '1. En last.fm/api/account/create crea una «API account» (gratis).\n2. Copia la API key y el Shared secret.\n3. Escribe tu usuario y contraseña de Last.fm (la contraseña no se guarda).',
                style: TextStyle(color: context.palette.textDim, fontSize: AppType.label)),
            TextField(controller: key, decoration: const InputDecoration(labelText: 'API key')),
            TextField(controller: sec, decoration: const InputDecoration(labelText: 'Shared secret')),
            TextField(controller: user, decoration: const InputDecoration(labelText: 'Usuario')),
            TextField(
                controller: pass,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Contraseña')),
          ]),
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => launchUrl(Uri.parse('https://www.last.fm/api/account/create'),
                  mode: LaunchMode.externalApplication),
              child: const Text('Abrir la página')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Conectar')),
        ],
      )),
    );
    if (ok == true) {
      final err = await LastFmService.instance
          .connect(key.text, sec.text, user.text, pass.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(err == null ? 'Last.fm conectado.' : 'Last.fm: $err')));
      }
    }
  }

  /// Compartir con amigos: mostrar el QR propio o recibir el de otro.
  Widget _shareCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Entre amigos',
              style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            'Si un amigo ya tiene claves, te las pasa con un QR y no tienes '
            'que crear cuentas.',
            style: TextStyle(
                color: context.palette.textDim,
                fontSize: AppType.caption,
                height: 1.4),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () async {
                  final got = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                          builder: (_) => const KeyShareReceiveScreen()));
                  if (got == true && mounted) _fill();
                },
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Recibir claves'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  // Primero se guarda lo que haya en los campos.
                  _copyToSettings();
                  await _s.save();
                  if (!mounted) return;
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const KeyShareSendScreen()));
                },
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Compartir mis claves'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Campos desde AiSettings (después de recibir claves).
  void _fill() {
    setState(() {
      _groq.text = _s.groqKey;
      _gemini.text = _s.geminiKey;
      _tavily.text = _s.tavilyKey;
      _setlist.text = _s.setlistKey;
      _audd.text = _s.auddKey;
      _apify.text = _s.apifyKey;
    });
  }

  void _copyToSettings() {
    _s.groqKey = _groq.text;
    _s.geminiKey = _gemini.text;
    _s.tavilyKey = _tavily.text;
    _s.setlistKey = _setlist.text;
    _s.auddKey = _audd.text;
    _s.apifyKey = _apify.text;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: AppTitle('Claves del asistente')),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Text(
                  'El asistente usa primero Gemini y, si falla o se acaba el '
                  'límite gratis, usa Groq. Sin ninguna clave usa reglas simples. '
                  'Las claves se guardan solo en este teléfono.',
                  style: TextStyle(color: context.palette.textDim, height: 1.45),
                ),
                const SizedBox(height: 8),
                Text(
                  'Lo mínimo: con solo Groq (gratis) ya funcionan el asistente, '
                  'el locutor, las letras, el ensayo y las lecciones. Las demás '
                  'claves son opcionales: Tavily mejora las fechas, setlist.fm '
                  'da la previa y la quiniela, AudD reconoce canciones y Apify '
                  'lee el Instagram de tus bares. Sin ninguna, la app usa reglas simples.',
                  style: TextStyle(color: context.palette.textDim, height: 1.45, fontSize: AppType.caption),
                ),
                if (AiSettings.secureFailed) ...[
                  const SizedBox(height: 12),
                  Text(
                    'El almacenamiento cifrado de este teléfono no respondió. '
                    'Por seguridad, las claves que pegues ahora solo duran '
                    'hasta cerrar la app.',
                    style: TextStyle(color: context.palette.amber, height: 1.4),
                  ),
                ],
                const SizedBox(height: 12),
                const _AiUsage(),
                const SizedBox(height: 16),
                _shareCard(),
                const SizedBox(height: 16),
                _keyCard(
                  name: 'Gemini (Google)',
                  subtitle: 'La principal. Gratis.',
                  url: 'https://aistudio.google.com/apikey',
                  steps:
                      '1. Toca «Abrir la página» e inicia sesión con Google.\n'
                      '2. Toca «Create API key» y copia la clave.\n'
                      '3. Vuelve aquí y toca «Pegar».',
                  c: _gemini,
                  hide: _hideGemini,
                  toggle: () => setState(() => _hideGemini = !_hideGemini),
                  hint: 'AIza…',
                ),
                _keyCard(
                  name: 'Groq',
                  subtitle: 'De respaldo. Gratis.',
                  url: 'https://console.groq.com/keys',
                  steps:
                      '1. Toca «Abrir la página» y crea tu cuenta.\n'
                      '2. Toca «Create API Key» y copia la clave.\n'
                      '3. Vuelve aquí y toca «Pegar».',
                  c: _groq,
                  hide: _hideGroq,
                  toggle: () => setState(() => _hideGroq = !_hideGroq),
                  hint: 'gsk_…',
                ),
                _keyCard(
                  name: 'Tavily (buscador web)',
                  subtitle: 'Para los conciertos. Gratis: 1.000 búsquedas al mes.',
                  url: 'https://app.tavily.com',
                  steps:
                      '1. Toca «Abrir la página» y crea tu cuenta (puedes usar Google).\n'
                      '2. En «API Keys» copia la clave que empieza por tvly-.\n'
                      '3. Vuelve aquí y toca «Pegar».',
                  c: _tavily,
                  hide: _hideTavily,
                  toggle: () => setState(() => _hideTavily = !_hideTavily),
                  hint: 'tvly-…',
                ),
                _keyCard(
                  name: 'setlist.fm (previa del concierto)',
                  subtitle: 'Opcional. Arma el setlist probable de tus bandas. Gratis para uso personal.',
                  url: 'https://www.setlist.fm/settings/api',
                  steps:
                      '1. Toca «Abrir la página» y crea tu cuenta gratis (Sign up).\n'
                      '2. En «API» toca «Apply for an API key»: en el uso escribe «Personal app, non-commercial».\n'
                      '3. Copia la clave que te dan, vuelve aquí y toca «Pegar».',
                  c: _setlist,
                  hide: _hideSetlist,
                  toggle: () => setState(() => _hideSetlist = !_hideSetlist),
                  hint: 'xxxxxxxx-xxxx-…',
                ),
                _keyCard(
                  name: 'AudD (reconocer canciones)',
                  subtitle: 'Opcional. Para «¿Qué suena?»: escucha unos segundos con el micrófono y te dice la canción.',
                  url: 'https://dashboard.audd.io/',
                  steps:
                      '1. Toca «Abrir la página» y crea tu cuenta (puedes usar Google).\n'
                      '2. Copia tu «API token» del panel.\n'
                      '3. Vuelve aquí y toca «Pegar».',
                  c: _audd,
                  hide: _hideAudd,
                  toggle: () => setState(() => _hideAudd = !_hideAudd),
                  hint: 'token de AudD',
                ),
                _keyCard(
                  name: 'Apify (Instagram de tus bares)',
                  subtitle: 'Opcional. Lee los flyers de tus bares. Gratis: 5 USD de crédito al mes.',
                  url: 'https://console.apify.com/settings/integrations',
                  steps:
                      '1. Toca «Abrir la página» y crea tu cuenta gratis (puedes usar Google).\n'
                      '2. En «API & Integrations» copia tu «Personal API token».\n'
                      '3. Vuelve aquí y toca «Pegar».\n'
                      '4. En Conciertos → Mis bares, escribe el @usuario de Instagram de cada bar.',
                  c: _apify,
                  hide: _hideApify,
                  toggle: () => setState(() => _hideApify = !_hideApify),
                  hint: 'apify_api_…',
                ),
                const SizedBox(height: 12),
                // Last.fm: registro opcional de lo que escuchas.
                ValueListenableBuilder<bool>(
                  valueListenable: LastFmService.instance.connected,
                  builder: (context, on, _) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.graphic_eq_rounded),
                      title: const Text('Last.fm (opcional)',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: ValueListenableBuilder<String>(
                        valueListenable: LastFmService.instance.lastError,
                        builder: (context, err, _) => Text(err.isNotEmpty
                            ? err
                            : on
                                ? 'Conectado como ${LastFmService.instance.user}. Registra lo que escuchas.'
                                : 'Registra lo que escuchas en tu perfil de Last.fm.'),
                      ),
                      trailing: TextButton(
                        onPressed: on
                            ? () => LastFmService.instance.disconnect()
                            : _connectLastFm,
                        child: Text(on ? 'Desconectar' : 'Conectar'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Avanzado: modelos'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                        controller: _groqModel,
                        autocorrect: false,
                        decoration:
                            const InputDecoration(labelText: 'Modelo de Groq'),
                      ),
                    ),
                    TextField(
                      controller: _geminiModel,
                      autocorrect: false,
                      decoration:
                          const InputDecoration(labelText: 'Modelo de Gemini'),
                    ),
                    Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Si un modelo deja de existir, el asistente avisa '
                        '"modelo no encontrado". Cámbialo aquí por otro.',
                        style:
                            TextStyle(color: context.palette.textDim, fontSize: AppType.caption),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton(onPressed: _save, child: const Text('Guardar')),
              ],
            ),
    );
  }
}


/// Uso de la IA hoy, por función, frente a su tope diario.
class _AiUsage extends StatelessWidget {
  const _AiUsage();

  static const _names = {
    AiFeature.asistente: 'Asistente',
    AiFeature.locutor: 'Locutor',
    AiFeature.letras: 'Letras',
    AiFeature.ecualizador: 'Ecualizador',
    AiFeature.conciertos: 'Conciertos',
    AiFeature.ensayo: 'Modo ensayo',
    AiFeature.otros: 'Otros',
  };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<AiFeature, int>>(
      future: AiBudget.usage(),
      builder: (context, snap) {
        final u = snap.data;
        if (u == null) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.palette.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Uso de IA hoy',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                  'Cada función tiene un tope diario para que ninguna se coma '
                  'la cuota gratis de las demás. Se reinicia a medianoche.',
                  style: TextStyle(
                      color: context.palette.textDim, fontSize: AppType.caption)),
              if (AiSettings.instance.groqKey.trim().isEmpty &&
                  AiSettings.instance.geminiKey.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      'Ojo: con solo Gemini gratis tienes unas 20 peticiones al día. '
                      'Agrega Groq (gratis) para que el asistente no se quede sin cuota.',
                      style: TextStyle(color: context.palette.amber, fontSize: AppType.caption)),
                ),
              const SizedBox(height: 8),
              for (final f in AiFeature.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text(_names[f] ?? f.name)),
                    Text('${u[f] ?? 0} de ${AiBudget.limitOf(f)}',
                        style: TextStyle(color: context.palette.textDim)),
                  ]),
                ),
            ],
          ),
        );
      },
    );
  }
}
