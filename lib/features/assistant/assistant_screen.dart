import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'assistant_viewmodel.dart';

import '../../widgets/liquid_glass.dart';
import '../../widgets/undo.dart';
import '../../widgets/section_header.dart';

import '../../models/song.dart';
import '../../widgets/cover_art.dart';
import '../../theme/app_theme.dart';
import '../../widgets/player_route.dart';
import '../ai_keys/ai_keys_screen.dart';
import '../song_list/song_list_screen.dart';
import '../../widgets/voice_input.dart';
import '../../core/format.dart';
import '../../core/app_navigator.dart';
import '../../theme/swatch.dart';

part 'widgets/assistant_widgets.dart';

/// Chat con el asistente: pide listas por ánimo o con tus propias palabras.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  AssistantViewModel get _vm => ref.read(assistantViewModelProvider.notifier);
  AssistantState get _st => ref.read(assistantViewModelProvider);
  List<ChatMsg> get _msgs => _st.msgs;
  bool get _busy => _st.busy;
  bool get _expanding => _st.expanding;
  bool get _noKeys => _st.noKeys;
  Map<AssistantResult, String> get _reused => _st.reused;

  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  void _stop() => _vm.stop();

  void _wantPrompt() {
    final p = AppNavigator.assistantPrompt.value;
    if (p == null || p.isEmpty) return;
    AppNavigator.assistantPrompt.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _send(p);
    });
  }

  @override
  void initState() {
    super.initState();
    AppNavigator.assistantPrompt.addListener(_wantPrompt);
    // La pestaña se construye al abrirla: atiende lo que se pidió antes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wantPrompt();
    });
  }

  @override
  void dispose() {
    AppNavigator.assistantPrompt.removeListener(_wantPrompt);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send(String text, {bool fresh = false}) async {
    if (text.trim().isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    setState(_input.clear);
    _toBottom();
    final out = await _vm.send(text, fresh: fresh);
    if (out == null || !mounted) return;
    _toBottom();
    if (out.cached) return;
    // Doble toque suave: la lista está lista.
    if (out.result.songs.isNotEmpty) {
      unawaited(HapticFeedback.lightImpact());
      Future<void>.delayed(
          const Duration(milliseconds: 120), HapticFeedback.lightImpact);
    }
    // Si la IA trajo bastante menos del máximo, pide un lote más.
    if (_vm.wantsMore(out.result)) await _expand(out.result);
  }

  Future<void> _save(AssistantResult r) async {
    final name = await _vm.save(r);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('Guardada como "$name" en Mi música.')));
  }

  void _close(ChatMsg m) {
    final c = _vm.close(m);
    if (c == null) return;
    final mm = ScaffoldMessenger.of(context);
    mm.clearSnackBars();
    mm.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      persist: false,
      content: const Text('Lista descartada'),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () {
          if (mounted) _vm.undoClose(c);
        },
      ),
    ));
  }

  Future<void> _expand(AssistantResult cur) async {
    if (_busy) return;
    _toBottom();
    final added = await _vm.expand(cur);
    if (added == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(added > 0
            ? 'Se agregaron $added canciones (${thousands(cur.songs.length)} en total).'
            : 'No encontré más canciones nuevas.')));
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const AiSettingsScreen()));
    await _vm.refreshKeys();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(assistantViewModelProvider);
    return ReadingScale(child: Builder(builder: _body));
  }

  Widget _body(BuildContext context) {
    return Scaffold(
      backgroundColor: context.look.glass ? Colors.transparent : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 6),
              child: Row(children: [
                _avatar(36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(context.look.title('Asistente'),
                            style: context.type.oswald(20)),
                      ),
                      Text(_vm.guideName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: context.palette.textDim, fontSize: AppType.caption)),
                    ],
                  ),
                ),
                // Ajustes de la IA siempre a mano; punto ámbar si falta la clave.
                IconButton(
                  tooltip: _noKeys
                      ? 'Ajustes de la IA (falta la clave)'
                      : 'Ajustes de la IA',
                  onPressed: _openSettings,
                  icon: Stack(clipBehavior: Clip.none, children: [
                    // Llave: el engranaje queda solo para «Ajustes» generales.
                    const Icon(Icons.key_rounded),
                    if (_noKeys)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: context.palette.amber),
                        ),
                      ),
                  ]),
                ),
                if (_msgs.isNotEmpty)
                  IconButton(
                    tooltip: 'Limpiar conversación',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: _clearChat,
                  ),
              ]),
            ),
            Expanded(
              // Desvanecido abajo: lo que sigue se ve como «hay más», no
              // como botones cortados contra el campo de texto.
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, 0.94, 1],
                ).createShader(r),
                blendMode: BlendMode.dstIn,
                child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_msgs.isEmpty) _welcome(),
                  for (var i = 0; i < _msgs.length; i++)
                    // La última respuesta se anuncia sola con TalkBack.
                    Semantics(
                      liveRegion: i == _msgs.length - 1 && !_msgs[i].fromUser,
                      child: _bubble(_msgs[i], i == _msgs.length - 1 && !_busy),
                    ),
                  if (_busy)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(children: [
                        _avatar(32),
                        const SizedBox(width: 10),
                        const _TypingDots(),
                        const SizedBox(width: 10),
                        Expanded(
                          // Si ya hay lista y solo se suman más, se dice.
                          child: Text(
                              _expanding
                                  ? 'Sumando más canciones a tu lista…'
                                  : 'Armando tu lista…',
                              style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: context.palette.textFaint)),
                        ),
                        TextButton.icon(
                          onPressed: _stop,
                          icon: const Icon(Icons.stop_rounded, size: 18),
                          label: const Text('Detener'),
                        ),
                      ]),
                    )),
                ],
              ),
              ),
            ),
            if (_noKeys)
              Material(
                color: glassFill(context, context.palette.surface),
                child: InkWell(
                  onTap: _openSettings,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                        border: Border(
                            top: BorderSide(color: glassEdge(context, context.palette.outline)))),
                    child: Row(children: [
                      Text('Funciona sin IA. ',
                          style: TextStyle(
                              fontSize: AppType.label,
                              color: context.palette.textDim)),
                      Text('Activar IA gratis ›',
                          style: TextStyle(
                              fontSize: AppType.label,
                              fontWeight: FontWeight.w700,
                              color: context.palette.redText)),
                    ]),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: InputDecoration(
                      hintText: 'Pide una lista…',
                      // Micrófono: pedirla hablando (se envía sola).
                      suffixIcon: _input.text.isEmpty
                          ? IconButton(
                              tooltip: 'Pedir por voz',
                              icon: Icon(Icons.mic_rounded,
                                  color: context.palette.amber),
                              onPressed: () async {
                                final t = await listenVoice(context,
                                    hint: _vm.repo.byMode('Ej: rock en español de los 90', 'Ej: salsa de los 90'));
                                if (t != null && mounted) unawaited(_send(t));
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: glassFill(context, context.palette.surfaceHigh),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: glassEdge(context, context.palette.outline)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: glassEdge(context, context.palette.outline)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide(color: context.palette.red),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: Builder(builder: (context) {
                    final empty = _input.text.trim().isEmpty;
                    return Ink(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: empty ? glassFill(context, context.palette.surfaceHigh) : context.palette.redBtn),
                      child: Semantics(
                        button: true,
                        enabled: !empty,
                        label: 'Enviar',
                        child: InkWell(
                          onTap: _busy || empty ? null : () => _send(_input.text),
                          child: Tooltip(
                            message: 'Enviar',
                            child: Icon(Icons.arrow_forward_rounded,
                                color: empty ? context.palette.textFaint : Colors.white),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}


/// Tres puntos que laten mientras el asistente piensa.
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: glassFill(context, context.palette.surface),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: glassEdge(context, context.palette.outline)),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Opacity(
                opacity: reduced
                    ? 0.8
                    : 0.3 +
                        0.7 *
                            (0.5 +
                                0.5 *
                                    math.sin(2 * math.pi * (_c.value - i * 0.18))),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: context.palette.textDim),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
