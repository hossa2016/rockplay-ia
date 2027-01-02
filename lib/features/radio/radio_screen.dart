import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/radio_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/mini_player.dart';
import '../../widgets/radio_play.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../../widgets/tip_card.dart';
import '../../widgets/liquid_glass.dart';


class RadioScreen extends ConsumerStatefulWidget {
  /// true = va dentro de la pestaña Buscar (sin barra ni mini player propios).
  final bool embedded;
  /// Búsqueda inicial (desde el filtro «Emisoras» de Buscar).
  final String initialQuery;
  const RadioScreen({super.key, this.embedded = false, this.initialQuery = ''});

  @override
  ConsumerState<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends ConsumerState<RadioScreen> {
  late final RadioRepository _svc = ref.read(radioRepositoryProvider);
  final TextEditingController _q = TextEditingController();
  List<RadioStation> _saved = [];
  List<RadioStation> _recent = [];
  List<RadioStation> _results = [];
  bool _colombia = true;
  bool _loading = true;
  bool _offline = false;
  String _lastQuery = '';

  @override
  void initState() {
    super.initState();
    _svc.changes.addListener(_loadSaved);
    _loadSaved();
    if (widget.initialQuery.isNotEmpty) _q.text = widget.initialQuery;
    _search();
  }

  @override
  void dispose() {
    _svc.changes.removeListener(_loadSaved);
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final s = await _svc.saved();
    final r = await _svc.recent();
    if (mounted) {
      setState(() {
        _saved = s;
        _recent = r;
      });
    }
  }

  Future<void> _search() async {
    final query = _q.text.trim();
    setState(() {
      _loading = true;
      _offline = false;
      _lastQuery = query;
    });
    try {
      final r = await _svc.search(query, colombiaOnly: _colombia);
      if (!mounted || query != _lastQuery) return;
      setState(() {
        _results = r;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _results = [];
        _loading = false;
        _offline = true;
      });
    }
  }

  Future<void> _toggleSave(RadioStation s, bool saved) async {
    if (saved) {
      await _svc.remove(s.id);
    } else {
      await _svc.save(s);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(saved ? 'Quitada de tus emisoras' : 'Guardada'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () => saved ? _svc.save(s) : _svc.remove(s.id),
        ),
      ));
  }

  Future<void> _addByLink() async {
    final r = await showModalBottomSheet<RadioStation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      builder: (_) => const _AddSheet(),
    );
    if (r != null) {
      await _svc.save(r);
      if (mounted) playStation(context, r);
    }
  }

  Widget _tile(RadioStation s) {
    final saved = _saved.any((x) => x.id == s.id);
    return ListenableBuilder(
      listenable: Listenable.merge(
          [_svc.song, _svc.playing]),
      builder: (context, _) {
        final current = stationIsCurrent(s);
        final playing = current && _svc.playing.value;
        final failed = current &&
            (_svc.error.value ?? '').contains('emisora');
        // Con letra grande, renglones más justos: la tarjeta no ocupa 1/5
        // de la pantalla.
        final big = MediaQuery.textScalerOf(context).scale(10) > 13;
        // TalkBack: la tarjeta es un botón «reproducir» con nombre limpio; el
        // botón de guardar sigue accesible por separado.
        return Semantics(
          container: true,
          button: true,
          label: '${s.shortName}, ${s.subtitle}${playing ? ', sonando' : ''}',
          onTapHint: 'reproducir',
          child: Container(
            margin: EdgeInsets.fromLTRB(16, 0, 16, big ? 8 : 10),
            decoration: BoxDecoration(
              color: current ? context.palette.surfaceHigh : context.palette.surface,
              border: Border.all(
                  color: current || failed ? context.palette.red : context.palette.outline,
                  width: current ? 1.5 : 1),
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              onTap: () => playStation(context, s),
              // Alto mínimo (no fijo): con nombres de 2 líneas el
              // subtítulo ya no se sale de la tarjeta.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Padding(
                padding: EdgeInsets.symmetric(vertical: big ? 6 : 10),
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    ExcludeSemantics(child: Stack(
                      alignment: Alignment.center,
                      children: [
                        StationLogo(station: s),
                        if (playing)
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: const Color.fromRGBO(0, 0, 0, 0.55),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Icon(Icons.graphic_eq_rounded,
                                color: context.palette.amber),
                          ),
                      ],
                    )),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ExcludeSemantics(child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.shortName,
                              maxLines: big ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: AppType.body,
                                  fontWeight: FontWeight.w700,
                                  color: current
                                      ? context.palette.redText
                                      : AppColors.text)),
                          const SizedBox(height: 2),
                          Text(
                              failed
                                  ? 'No se pudo reproducir · toca para reintentar'
                                  : (current ? 'EN VIVO' : s.subtitle),
                              maxLines: big ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: AppType.caption,
                                  color: failed
                                      ? context.palette.amber
                                      : context.palette.textDim)),
                        ],
                      )),
                    ),
                    IconButton(
                      tooltip: saved
                          ? 'Quitar de mis emisoras'
                          : 'Guardar en mis emisoras',
                      icon: Icon(
                          saved
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          color: saved ? context.palette.amber : context.palette.textDim),
                      onPressed: () => _toggleSave(s, saved),
                    ),
                  ],
                ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _label(String t) => SectionTitle(t);

  /// Fila horizontal con las últimas emisoras escuchadas.
  /// Recientes que no están ya en «Mis emisoras» (no se repiten).
  List<RadioStation> get _recentOnly {
    final ids = {for (final x in _saved) x.id};
    return [for (final r in _recent) if (!ids.contains(r.id)) r];
  }

  Widget _recentRow() {
    final rec = _recentOnly;
    return SizedBox(
      height: rowHeight(context, 112),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: rec.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final s = rec[i];
          return Semantics(
            button: true,
            label: 'Escuchar ${s.shortName}',
            child: InkWell(
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
              onTap: () => playStation(context, s),
              child: SizedBox(
                width: 84,
                child: Column(children: [
                  StationLogo(station: s, size: 64),
                  const SizedBox(height: 6),
                  Text(s.shortName,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppType.caption,
                          height: 1.15,
                          color: context.palette.textDim)),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _body();
    if (widget.embedded) return list;
    // Pantalla suelta (por si se abre fuera de Buscar).
    return GlassPage(child: Scaffold(
      appBar: AppBar(title: AppTitle('Radio en vivo')),
      bottomNavigationBar: const MiniPlayer(),
      body: list,
    ));
  }

  Widget _body() {
    final savedIds = {for (final s in _saved) s.id};
    final shown = [for (final s in _results) if (!savedIds.contains(s.id)) s];
    return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Buscar emisora',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _q.clear();
                          _search();
                        },
                      ),
              ),
              onChanged: (_) => setState(() {}),
                ),
              ),
              // Acción visible en vez de un ⋮ que no decía qué tenía.
              IconButton(
                tooltip: 'Agregar emisora por enlace',
                icon: const Icon(Icons.add_link_rounded),
                onPressed: _addByLink,
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Dense(child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('Colombia')),
                ButtonSegment(value: false, label: Text('Mundo')),
              ],
              selected: {_colombia},
              onSelectionChanged: (v) {
                setState(() => _colombia = v.first);
                _search();
              },
            )),
          ),
          if (_recentOnly.isNotEmpty && _lastQuery.isEmpty) ...[
            _label(context.look.title('Escuchadas hace poco')),
            _recentRow(),
          ],
          if (_saved.isNotEmpty) ...[
            _label(context.look.title('Mis emisoras')),
            if (_saved.length > 1)
              // Consejo de una vez (antes una frase fija siempre visible).
              const TipCard(
                  id: 'radio_reordenar',
                  text: 'Mantén pulsada una emisora para cambiarla de lugar.'),
            // Se ordenan manteniendo pulsada una emisora y arrastrando.
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              padding: EdgeInsets.zero,
              onReorderItem: (a, to) {
                HapticFeedback.selectionClick();
                final l = List<RadioStation>.of(_saved);
                l.insert(to, l.removeAt(a));
                setState(() => _saved = l);
                _svc.move(a, to > a ? to + 1 : to);
              },
              children: [
                for (var i = 0; i < _saved.length; i++)
                  ReorderableDelayedDragStartListener(
                    key: ValueKey('saved-${_saved[i].id}'),
                    index: i,
                    child: _tile(_saved[i]),
                  ),
              ],
            ),
          ],
          _label(_lastQuery.isEmpty
              ? RadioLogic.listTitle(colombia: _colombia, general: _svc.general)
              : context.look.title('Resultados')),
          if (_loading)
            const SkeletonList(count: 5, shrinkWrap: true)
          else if (_offline)
            StateMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Sin conexión con el directorio',
              message: 'Tus emisoras guardadas siguen funcionando.',
              actionLabel: 'Reintentar',
              onAction: _search,
              isError: true,
            )
          else if (shown.isEmpty)
            StateMessage(
              icon: Icons.search_off_rounded,
              title: _lastQuery.isEmpty
                  ? 'No hay emisoras para mostrar'
                  : 'Sin resultados para «$_lastQuery»',
              message: 'Prueba otro nombre o cambia a Mundo.',
            )
          else
            for (final s in shown) _tile(s),
        ],
    );
  }
}

class _AddSheet extends StatefulWidget {
  const _AddSheet();

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _url = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  String? get _nameErr {
    if (_name.text.isEmpty) return null;
    if (_name.text.trim().length > 40) return 'Máximo 40 letras';
    return null;
  }

  String? get _urlErr {
    final u = _url.text.trim();
    if (u.isEmpty) return null;
    if (!(u.startsWith('http://') || u.startsWith('https://'))) {
      return 'Debe empezar con http:// o https://';
    }
    return null;
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 40 &&
      _url.text.trim().isNotEmpty &&
      _urlErr == null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Agregar emisora',
              style: TextStyle(fontSize: AppType.titleSm, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                labelText: 'Nombre', errorText: _nameErr),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                labelText: 'Enlace de la transmisión',
                hintText: 'https://…',
                errorText: _urlErr),
          ),
          Padding(
            padding: EdgeInsets.only(top: 8, bottom: 14),
            child: Text(
                'Pega el enlace directo del audio (suele estar en la web de la emisora).',
                style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _valid
                  ? () => Navigator.pop(context,
                      ProviderScope.containerOf(context, listen: false)
                          .read(radioRepositoryProvider)
                          .custom(_name.text, _url.text))
                  : null,
              child: const Text('Guardar y escuchar'),
            ),
          ),
        ],
      ),
    );
  }
}

class RadioLogic {
  RadioLogic._();

  static String listTitle({required bool colombia, required bool general}) =>
      '${general ? 'Populares' : 'Rock'} en ${colombia ? 'Colombia' : 'el mundo'}';
}
