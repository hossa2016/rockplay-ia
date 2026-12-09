import 'radio_screen.dart';
import 'lessons_screen.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/recognize_sheet.dart';
import '../services/deezer_service.dart';
import '../widgets/tip_card.dart';

import '../models/song.dart';
import '../services/music_api_service.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';
import '../widgets/music_card.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/undo.dart';
import '../widgets/state_views.dart';
import '../services/lyrics_service.dart';
import 'song_list_screen.dart';
import 'dj_screen.dart';
import 'artist_screen.dart';
import '../services/mix_service.dart';
import '../services/artist_info_service.dart';
import '../services/prefs.dart';
import '../services/download_service.dart';
import '../services/block_service.dart';
import 'offline_screen.dart';
import '../services/app_log.dart';

/// Pide buscar algo en la pestaña Buscar desde fuera (ej. «Escuchar banda»).
final ValueNotifier<String?> searchWantQuery = ValueNotifier<String?>(null);

class SearchScreen extends StatefulWidget {
  final String title;
  final String hint;
  final String intro;
  final String querySuffix;

  const SearchScreen({
    super.key,
    this.title = 'Buscar',
    this.hint = 'Artista o canción',
    this.intro = 'Encuentra artistas, álbumes y canciones',
    this.querySuffix = '',
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final MusicApiService _api = MusicApiService();
  List<Song> _results = [];
  /// Filtro de resultados: 0 todo, 1 canciones, 2 artistas.
  int _filter = 0;
  bool _loading = false;
  /// Artista que coincide con la búsqueda (fila «Artista» arriba).
  ArtistInfo? _artist;
  bool _artistLoading = false;
  bool _searched = false;
  String? _error;
  int _searchId = 0;
  bool _more = false;
  List<String> _history = [];

  // Sugerencias instantáneas mientras escribes (Deezer, sin pulsar Enter).
  final DeezerService _dz = DeezerService();
  List<String> _sugs = const <String>[];
  bool _showSugs = false;
  Timer? _debounce;
  String _lastTyped = '';

  void _onTyping() {
    final q = _controller.text.trim();
    if (q == _lastTyped) return;
    _lastTyped = q;
    _debounce?.cancel();
    if (q.length < 2) {
      if (_sugs.isNotEmpty || _showSugs) {
        setState(() {
          _sugs = const <String>[];
          _showSugs = false;
        });
      }
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final r = await _dz.suggest(q);
      if (!mounted || _controller.text.trim() != q) return;
      setState(() {
        _sugs = r;
        _showSugs = r.isNotEmpty;
      });
    });
  }

  Widget _suggestBox() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
          side: BorderSide(color: AppColors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final t in _sugs.take(6))
            InkWell(
              onTap: () => _useSuggestion(t),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    Icon(
                        t.contains(' - ')
                            ? Icons.music_note_rounded
                            : Icons.person_rounded,
                        size: 20,
                        color: AppColors.textDim),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: AppType.bodySm,
                              fontWeight: FontWeight.w600)),
                    ),
                    Icon(Icons.north_west_rounded,
                        size: 18, color: AppColors.textFaint),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadHistory();
    searchWantQuery.addListener(_wantQuery);
    // La pestaña se construye al abrirla: atiende lo que se pidió antes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wantQuery();
    });
    _controller.addListener(_onTyping);
  }

  String get _histKey => modeKey('search_hist_${widget.title}');

  Future<void> _loadHistory() async {
    try {
      final sp = await Prefs.get();
      final l = sp.getStringList(_histKey) ?? [];
      if (mounted) setState(() => _history = l);
    } catch (e) { AppLog.w('search_screen', e); }
  }

  Future<void> _saveHistory(String q) async {
    final l = [q, ..._history.where((e) => e.toLowerCase() != q.toLowerCase())]
        .take(10)
        .toList();
    _history = l;
    try {
      final sp = await Prefs.get();
      await sp.setStringList(_histKey, l);
    } catch (e) { AppLog.w('search_screen', e); }
  }

  Future<void> _clearHistory() async {
    final old = List<String>.of(_history);
    setState(() => _history = []);
    try {
      final sp = await Prefs.get();
      await sp.remove(_histKey);
    } catch (e) { AppLog.w('search_screen', e); }
    if (!mounted) return;
    showUndo(context, 'Búsquedas recientes borradas', () async {
      if (!mounted) return;
      setState(() => _history = old);
      try {
        final sp = await Prefs.get();
        await sp.setStringList(_histKey, old);
      } catch (e) { AppLog.w('search_screen', e); }
    });
  }

  void _wantQuery() {
    final q = searchWantQuery.value;
    if (q == null || q.isEmpty) return;
    searchWantQuery.value = null;
    _useSuggestion(q);
  }

  @override
  void dispose() {
    searchWantQuery.removeListener(_wantQuery);
    _debounce?.cancel();
    _controller.dispose();
    _api.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    unawaited(_saveHistory(q));
    _debounce?.cancel();
    _lastTyped = q;
    setState(() {
      _showSugs = false;
      _loading = true;
      _searched = true;
      _error = null;
      _localQ = q;
      _localAll = false;
    });
    final id = ++_searchId;
    _results = [];
    _more = true;
    _artist = null;
    _artistLoading = true;
    // ¿La búsqueda es un artista? Entonces se muestra su fila arriba.
    unawaited(ArtistInfoService.instance.artist(q).then((a) {
      if (!mounted || id != _searchId) return;
      final match = a != null && _sameName(a.name, q);
      setState(() {
        _artist = match ? a : null;
        _artistLoading = false;
      });
    }).catchError((_) {
      if (mounted && id == _searchId) setState(() => _artistLoading = false);
    }));
    try {
      var first = true;
      await for (final r
          in _api.searchStream('$q${widget.querySuffix}', max: 300)) {
        if (!mounted || id != _searchId) return;
        setState(() {
          _results = r;
          if (first) _loading = false;
          first = false;
        });
      }
      if (!mounted || id != _searchId) return;
      setState(() {
        _loading = false;
        _more = false;
      });
    } catch (e) {
      if (!mounted || id != _searchId) return;
      setState(() {
        _loading = false;
        _more = false;
        if (_results.isEmpty) {
          _error =
              'No se pudo buscar. Revisa tu conexión e inténtalo de nuevo.';
        }
      });
    }
  }

  void _useSuggestion(String q) {
    _controller.text = q;
    _search();
  }

  String _gFilter = 'Todos';

  List<String> get _genres {
    if (!MusicModeService.general) return _rockGenres;
    if (_gFilter == 'Mis géneros') {
      final f = PulsoPrefs.favGenres.value;
      if (f.isNotEmpty) return f;
    }
    if (_gFilter == 'En español') {
      return const [
        'Pop latino',
        'Salsa',
        'Reguetón',
        'Vallenato',
        'Baladas',
        'Rock en español',
        'Merengue',
        'Bachata',
      ];
    }
    return _allGenres;
  }

  static List<String> get _allGenres => MusicModeService.general
      ? const [
          'Pop',
          'Salsa',
          'Reguetón',
          'Vallenato',
          'Rock',
          'Electrónica',
          'Jazz',
          'Clásica',
        ]
      : _rockGenres;

  static const List<String> _rockGenres = [
    'Grunge',
    'Rock en español',
    'Heavy metal',
    'Rock clásico',
    'Hard rock',
    'Punk rock',
    'Rock alternativo',
    'Indie rock',
  ];

  Widget _label(String t, {String? action, VoidCallback? onAction}) =>
      SectionTitle(t,
          actionLabel: action,
          onAction: onAction,
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 8));

  static bool _sameName(String a, String b) {
    String n(String x) => x
        .toLowerCase()
        .replaceAll(RegExp(r'^the\s+'), '')
        .replaceAll(RegExp(r'[^a-z0-9áéíóúñü]'), '');
    return n(a) == n(b);
  }

  /// Nombres de la cuadrícula que corresponden a un mix con otro título.
  static const Map<String, String> _genreAlias = {
    'grunge': 'Grunge y 90s',
    'rock alternativo': 'Alternativo 2000s',
    'indie rock': 'Indie y brit',
  };

  /// El mix de un género (por nombre exacto o por alias), si existe.
  static MixDef? _mixFor(String name) {
    final want = (_genreAlias[name.toLowerCase()] ?? name).toLowerCase();
    for (final d in MixService.genre) {
      if (d.title.toLowerCase() == want) return d;
    }
    return null;
  }

  /// Un género abre su mix armado (como en Inicio); si no hay, busca.
  void _openGenre(String name) {
    final def = _mixFor(name);
    if (def == null) {
      _useSuggestion(name);
      return;
    }
    final d = def;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SongListScreen(
        title: d.title,
        subtitle: d.subtitle,
        colors: d.colors,
        stream: MixService.buildMix(MixService.pool(d),
            pick: 70, perArtist: 4, keepOrder: true),
        emptyMessage:
            'No se pudo armar el mix. Revisa tu conexión e inténtalo de nuevo.',
      ),
    ));
  }

  Widget _genreTile(int i) {
    final name = _genres[i];
    final c = AppPalettes.cards[i % AppPalettes.cards.length];
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c,
          ),
        ),
        child: InkWell(
          onTap: () => _openGenre(name),
          child: Stack(children: [
            Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.all(14),
              child: Text(name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppType.body,
                      height: 1.1)),
            ),
            // ▶ solo si el género tiene mix (si no, toca para buscar).
            if (_mixFor(name) != null)
              const Positioned(
                right: 8,
                bottom: 8,
                child: Icon(Icons.play_arrow_rounded,
                    size: 20, color: Colors.white),
              ),
          ]),
        ),
      ),
    );
  }

  /// Fila «Artista» arriba de las canciones.
  /// Filtros: Todo · Canciones · Artistas · Letra · Emisoras.
  Widget _filterChips() {
    Widget chip(String label, bool sel, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
              label: Text(label), selected: sel, onSelected: (_) => onTap()),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(children: [
        chip('Todo', _filter == 0, () => setState(() => _filter = 0)),
        chip('Canciones', _filter == 1, () => setState(() => _filter = 1)),
        chip('Artistas', _filter == 2, () => setState(() => _filter = 2)),
        chip('Letra', false, _byLyric),
        chip('Emisoras', false, () => Navigator.of(context).push(
            MaterialPageRoute<void>(
                builder: (_) =>
                    RadioScreen(initialQuery: _controller.text.trim())))),
      ]),
    );
  }

  Widget _artistRow() {
    // Sin esqueleto: la fila entra deslizándose solo si hay coincidencia
    // (antes aparecía un brillo que luego desaparecía y la lista saltaba).
    final a = _artistLoading ? null : _artist;
    if (a == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ArtistScreen(name: a.name))),
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.outline),
              borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
            ),
            child: Row(children: [
              ClipOval(
                child: a.picture.isEmpty
                    ? Container(
                        width: 56,
                        height: 56,
                        color: AppColors.surfaceHigh,
                        child: Icon(Icons.person_rounded,
                            color: AppColors.textDim))
                    : Image.network(a.picture,
                        width: 56,
                        height: 56,
                        cacheWidth: 168,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                            width: 56,
                            height: 56,
                            color: AppColors.surfaceHigh)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('Artista · Ver discos ›',
                        style: TextStyle(
                            fontSize: AppType.label, color: AppColors.textDim)),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  foregroundColor: AppColors.redText,
                  side: BorderSide(color: AppColors.outline),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => openArtistMix(context, a.name),
                child: const Text('Mix ▸'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// «En tu teléfono»: tus MP3 y descargadas que coinciden, primero (suenan
  /// sin datos). Antes Buscar solo miraba YouTube.
  /// Búsqueda con la que se armó «En tu teléfono» (la última hecha, no lo
  /// que se va escribiendo) y si se ven todas.
  String _localQ = '';
  bool _localAll = false;
  String _localFor = '';
  int _localRev = -1;
  List<Song> _localHits = const [];

  Widget _localMatches() {
    final q = _localQ;
    if (q.length < 2) return const SizedBox.shrink();
    // Sin tildes ni mayúsculas: «cancion» encuentra «Canción». Se calcula
    // una vez por búsqueda (no en cada redibujo).
    if (_localFor != q || _localRev != DownloadService.instance.revision.value) {
      _localFor = q;
      _localRev = DownloadService.instance.revision.value;
      _localHits = DownloadService.instance.search([
        for (final w in q.split(RegExp(r'\s+')))
          if (BlockService.norm(w).isNotEmpty) BlockService.norm(w)
      ]);
    }
    final hits = _localHits;
    if (hits.isEmpty) return const SizedBox.shrink();
    final shown = _localAll ? hits.take(100).toList() : hits.take(5).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [
          Expanded(
            child: SectionTitle('En tu teléfono',
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 4)),
          ),
          if (hits.length > 5)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => setState(() => _localAll = !_localAll),
              child: Text(_localAll
                  ? 'Ver menos'
                  : hits.length > 100
                      ? 'Ver 100 de ${thousands(hits.length)}'
                      : 'Ver todas (${hits.length})'),
            )
          else
            Text('${hits.length}',
                style: TextStyle(
                    fontSize: AppType.label, color: AppColors.textFaint)),
        ]),
      ),
      for (var i = 0; i < shown.length; i++)
        MusicCard(
          song: shown[i],
          onTap: () => playSongs(context, hits, i, source: 'Búsqueda'),
          trailing: Icon(Icons.offline_pin_rounded,
              size: 20, color: AppColors.amber),
        ),
    ]);
  }

  Widget _intro() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        // Aprender: rutas de historia narradas.
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: ListTile(
            leading: Icon(Icons.school_rounded, color: AppColors.amber),
            title: const Text('Lecciones de historia',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Escucha cómo nació cada género, con datos narrados',
                style: TextStyle(color: AppColors.textDim)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const LessonsScreen())),
          ),
        ),
        if (_history.isNotEmpty) ...[
          const SizedBox(height: 10),
          _label('Recientes', action: 'Borrar', onAction: _clearHistory),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in _history)
                Material(
                  color: AppColors.surfaceHigh,
                  shape: StadiumBorder(
                      side: BorderSide(color: AppColors.outline)),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _useSuggestion(h),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Text(h,
                          style: const TextStyle(
                              fontSize: AppType.label, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        _label('Explorar por género'),
        // Filtros de la grilla de géneros, justo debajo de su título.
        if (MusicModeService.general)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Dense(
                child: Row(children: [
                  for (final f in const ['Todos', 'Mis géneros', 'En español'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f),
                        selected: _gFilter == f,
                        onSelected: (_) => setState(() => _gFilter = f),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        Dense(child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.3,
          children: [for (var i = 0; i < _genres.length; i++) _genreTile(i)],
        )),
      ],
    );
  }

  /// Buscar por letra: «la que dice algo de una luz que no se apaga…».
  Future<void> _byLyric() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: FutureBuilder<List<(String, String, String)>>(
          future: LyricsService.instance.byLyric(q),
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final l = snap.data ?? const [];
            return ListView(shrinkWrap: true, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                    l.isEmpty ? 'No encontré esa letra.' : 'Canciones con esa letra',
                    style: const TextStyle(
                        fontSize: AppType.title, fontWeight: FontWeight.w800)),
              ),
              for (final (a, t, line) in l)
                ListTile(
                  title: Text('$t · $a',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: line.isEmpty
                      ? null
                      : Text('«$line»',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.amber, fontStyle: FontStyle.italic)),
                  onTap: () {
                    Navigator.of(c).pop();
                    _controller.text = '$a $t';
                    _search();
                  },
                ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _body() {
    // Lo del teléfono sale de una vez; internet llega después.
    if (_loading) {
      return Column(children: [
        Flexible(child: SingleChildScrollView(child: _localMatches())),
        const Expanded(child: SkeletonList()),
      ]);
    }
    if (_error != null) {
      // Sin internet igual se ve lo que tienes en el teléfono.
      return ListView(children: [
        _localMatches(),
        StateMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Sin conexión',
        message: _error!,
        actionLabel: 'Reintentar',
        onAction: _search,
        isError: true,
      ),
      ]);
    }
    if (!_searched) return _intro();
    if (_results.isEmpty) {
      return ListView(children: [
        _localMatches(),
        StateMessage(
          icon: Icons.search_off_rounded,
          title: 'Sin resultados en internet',
          message: 'Prueba con otro nombre, o si recuerdas un pedazo de la letra, búscala por letra.',
          actionLabel: '¿Buscar por letra?',
          onAction: _byLyric,
        ),
      ]);
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: _filter == 2 ? 1 : _results.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _filterChips(),
              if (_filter != 1)
              AnimatedSize(
                duration: AppMotion.of(context, AppMotion.base),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _artistRow(),
              ),
              const TipCard(
                  id: 'buscar_resultados',
                  text: 'Mantén pulsada una canción para más opciones.'),
              _localMatches(),
              if (_filter != 2)
              Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: SectionTitle('Canciones',
                        padding: const EdgeInsets.fromLTRB(0, 8, 0, 4)),
                  ),
                  Text(
                      _more
                          ? '${_results.length} · cargando más…'
                          : '${_results.length}',
                      style: TextStyle(
                          fontSize: AppType.label, color: AppColors.textFaint)),
                ]),
                // Frase larga: quizá es un pedazo de la letra.
                if (_controller.text.trim().split(RegExp(r'\s+')).length >= 4)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
                    onPressed: _byLyric,
                    icon: const Icon(Icons.lyrics_outlined, size: 18),
                    label: const Text('¿Es parte de una letra? Buscar por letra'),
                  ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48)),
                      onPressed: () => playSongs(context, _results, 0,
                          source: 'Búsqueda'),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Reproducir'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          side: BorderSide(color: AppColors.outline)),
                      onPressed: () {
                        final list = List<Song>.of(_results)..shuffle();
                        playSongs(context, list, 0, source: 'Búsqueda');
                      },
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Aleatorio'),
                    ),
                  ),
                ]),
              ],
            ),
          ),
            ],
          );
        }
        final idx = i - 1;
        final song = _results[idx];
        return FadeIn(
          order: idx,
          child: MusicCard(
            song: song,
            onTap: () => playSongs(context, _results, idx, source: 'Búsqueda'),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            AppSearchField(
              controller: _controller,
              hint: MusicModeService.general && widget.hint == 'Artista o canción'
                  ? 'Artista, canción o género'
                  : widget.hint,
              onSubmit: _search,
              onMic: () async {
                final q = await showRecognizeSheet(context);
                if (q == null || !mounted) return;
                _controller.text = q;
                unawaited(_search());
              },
            ),
            if (_showSugs) _suggestBox(),
            const SizedBox(height: 4),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: KeyedSubtree(
                  key: ValueKey<String>(
                      '$_loading-$_searched-${_error != null}-$_searchId-${_results.isEmpty}'),
                  child: _body(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
