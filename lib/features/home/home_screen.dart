import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../../core/app_routes.dart';

import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/rock_decor.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../../widgets/pressable.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/liquid_intro.dart';
import '../taste/seed_bands_screen.dart';
import '../hubs/hubs_screen.dart';
import '../../widgets/live_for_you.dart';
import 'dart:async';
import '../dj/dj_screen.dart';
import '../../core/providers.dart';
import '../../data/repositories/home_extras_repository.dart';
import '../../models/mix_def.dart';
import 'home_viewmodel.dart';
import '../../core/app_navigator.dart';
import '../../widgets/radio_play.dart';
import '../../widgets/update_banner.dart';
import '../../widgets/phone_guide_notice.dart';
import '../../widgets/scroll_sheet.dart';
import '../../theme/swatch.dart';
import '../../data/repositories/concert_peek_repository.dart';

part 'widgets/home_widgets.dart';
part 'widgets/home_sections.dart';
part 'widgets/home_header.dart';
part 'widgets/home_discover.dart';
part 'widgets/home_rows.dart';

HomeExtras _hx(BuildContext c) =>
    ProviderScope.containerOf(c, listen: false).read(homeExtrasProvider);

/// La pestaña Inicio (el armazón con las pestañas está en
/// features/shell/main_shell.dart).
class HomeTab extends ConsumerStatefulWidget {
  final ValueChanged<int> onNavigate;
  const HomeTab({super.key, required this.onNavigate});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

/// Inicio solo dibuja: los datos y lo que elige el usuario viven en
/// [homeViewModelProvider] y los proveedores de home_viewmodel.dart.
class _HomeTabState extends ConsumerState<HomeTab> {
  HomeViewModel get _vm => ref.read(homeViewModelProvider.notifier);
  HomeUi get _ui => ref.watch(homeViewModelProvider);
  int get _disc => _ui.disc;
  String get _sceneFilter => _ui.sceneFilter;
  bool get _mixStarting => _ui.mixStarting;
  bool get _nudgeClosed => _ui.nudgeClosed;

  HomeRecent? get _home => ref.watch(homeRecentProvider).value;
  bool get _loading => _home == null;
  List<Song> get _recent => _home?.recent ?? const [];
  int get _favCount => _home?.favCount ?? 0;

  /// Títulos de los mixes diarios (para no repetirlos en los accesos).
  Set<String> get _dailyTitles => {
        for (final m
            in ref.watch(dailyMixesProvider(homeMixDay())).value ?? const <MixDef>[])
          m.title
      };

  @override
  void initState() {
    super.initState();
    AppNavigator.homeAction.addListener(_wantAction);
    _homeScroll.addListener(_onHomeScroll);
    _hx(context).loadStops();
    _hx(context).loadRecents();
    unawaited(_loadConcertBands());
  }

  // Cuántas de tus bandas tienen conciertos (para el acceso «Conciertos»).
  int _concertBands = 0;

  Future<void> _loadConcertBands() async {
    try {
      final n =
          await ref.read(concertPeekRepositoryProvider).myBandsWithConcerts();
      if (mounted && n != _concertBands) setState(() => _concertBands = n);
    } catch (_) {}
  }

  @override
  void dispose() {
    _homeScroll.removeListener(_onHomeScroll);
    _homeScroll.dispose();
    _scrolledN.dispose();
    AppNavigator.homeAction.removeListener(_wantAction);
    super.dispose();
  }

  void _wantAction() {
    final a = AppNavigator.homeAction.value;
    if (a == null) return;
    AppNavigator.homeAction.value = null;
    if (a == 'mix') _playMix();
    if (a == 'mixnow') _playMixNow();
  }

  // Portada nítida: la carátula de Deezer (500 px) en lugar de la miniatura
  // de YouTube ampliada; mientras llega, la miniatura.


  String _greeting() => HomeData.greeting(dayPart(), _hx(context).userName.value);

  List<MixDef> _hourMixes() => HomeData.hourMixes();

  Widget _nudgeCard() {
    return Builder(
      builder: (context) {
        final n = ref.watch(nudgeProvider).value;
        final above = liveForYouShown.value;
        if (n == null ||
            _nudgeClosed ||
            (above != null &&
                _hx(context).sameName(above.band, n.band))) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Material(
            color: glassFill(context, context.palette.surface),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              side: BorderSide(color: context.palette.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                context.router.openConcerts(band: n.band).then((band) {
                  if (band != null && band.isNotEmpty) _listenBand(band);
                });
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
                child: Row(children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle, gradient: context.palette.accent),
                    child: Icon(n.icon, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: AppType.bodySm,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(n.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: AppType.label,
                                height: 1.3,
                                color: context.palette.textDim)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ocultar sugerencia',
                    icon: Icon(Icons.close_rounded,
                        color: context.palette.textDim, size: 20),
                    onPressed: _vm.closeNudge,
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Se escuchan aquí y no solo dentro de los builders anidados, para que
    // los datos no se suelten (ni se vuelvan a pedir) al redibujar.
    ref.watch(homeViewModelProvider);
    ref.watch(homeRecentProvider);
    ref.watch(dailyMixesProvider(homeMixDay()));
    ref.watch(lastRadioProvider);
    ref.watch(backupDueProvider);
    ref.watch(nudgeProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: context.palette.red,
        onRefresh: _vm.refresh,
        child: Stack(children: [
        CustomScrollView(
          controller: _homeScroll,
          slivers: [
            ValueListenableBuilder<bool>(
                valueListenable: _scrolledN,
                builder: (context, scrolled, _) =>
                    _sliverHeader(context, scrolled)),
            SliverPadding(
              padding: const EdgeInsets.only(top: 0, bottom: 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Como mucho un aviso propio además de la actualización:
                  // el corte de música manda; si no hay, la guía del
                  // teléfono o el respaldo (antes podían salir 4 seguidos).
                  _stopNotice(),
                  const UpdateBanner(),
                  _quietWhenStop(const PhoneGuideNotice()),
                  _quietWhenStop(_backupNotice()),
                  // Primero lo que se usa para poner música ya: seguir
                  // escuchando, tu mix y los conciertos de tus bandas.
                  SectionTitle(
                    'Seguir escuchando',
                    actionLabel: _recent.isEmpty ? null : 'Ver historial',
                    onAction: () {
                      AppNavigator.openLibrary(AppNavigator.libraryHistory);
                    },
                  ),
                  _recentSection(),
                  const SizedBox(height: 8),
                  _personalMix(),
                  const LiveForYou(),
                  // Después, accesos y mixes del día.
                  _quickAccess(),
                  const HomeHubsRow(),
                  _dailyRow(),
                  const SizedBox(height: 12),
                  _nudgeCard(),
                  const SectionTitle('Descubrir'),
                  KeyedSubtree(key: _discKey, child: _discoverChips()),
                  const SizedBox(height: 14),
                  _discoverBody(),
                  // La tarjeta «Próximos conciertos» se quitó de Inicio: los
                  // de tus bandas ya salen arriba y la agenda completa está en
                  // Inicio › En vivo.
                ]),
              ),
            ),
            // Cristal: el contenido pasa por detrás de la barra de vidrio;
            // este espacio deja ver el final de la lista sobre ella.
            SliverToBoxAdapter(
                child: SizedBox(height: MediaQuery.paddingOf(context).bottom)),
          ],
        ),
        // Franja bajo la barra de estado (hora, batería): sin ella, al
        // bajar, las tarjetas pasaban por detrás de los íconos del sistema.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _scrolledN,
              builder: (context, scrolled, _) => AnimatedOpacity(
                opacity: scrolled ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: ColoredBox(color: context.palette.bg),
              ),
            ),
          ),
        ),
        ]),
      ),
    );
  }

  final GlobalKey _discKey = GlobalKey();

  /// Acceso rápido «Lanzamientos»: baja hasta Descubrir con esa pestaña.
  void _openReleases() {
    HapticFeedback.selectionClick();
    _vm.setDisc(1);
    // Descubrir puede no estar construido todavía (lista perezosa): se
    // baja de a poco hasta que aparece y luego se centra.
    var tries = 0;
    void step(_) {
      if (!mounted) return;
      final ctx = _discKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            alignment: 0.1,
            duration: AppMotion.of(context, AppMotion.slow),
            curve: Curves.easeOutCubic);
        return;
      }
      if (!_homeScroll.hasClients || tries++ > 8) return;
      final p = _homeScroll.position;
      _homeScroll.jumpTo((p.pixels + 700).clamp(0.0, p.maxScrollExtent));
      WidgetsBinding.instance.addPostFrameCallback(step);
    }
    WidgetsBinding.instance.addPostFrameCallback(step);
  }

  final ScrollController _homeScroll = ScrollController();

  /// true cuando Inicio ya no está arriba del todo (fondo de la cabecera).
  final ValueNotifier<bool> _scrolledN = ValueNotifier<bool>(false);

  void _onHomeScroll() {
    final s = _homeScroll.hasClients && _homeScroll.offset > 8;
    if (s != _scrolledN.value) _scrolledN.value = s;
  }



}
