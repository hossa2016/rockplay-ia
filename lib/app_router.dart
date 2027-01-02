import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/app_routes.dart';
import 'features/ai_keys/ai_keys_screen.dart';
import 'features/alarms/alarm_edit_screen.dart';
import 'features/alarms/alarm_ring_screen.dart';
import 'features/amp/amp_tuner_screen.dart';
import 'features/artist/artist_screen.dart';
import 'features/concerts/concerts_screen.dart';
import 'features/data/data_settings_screen.dart';
import 'features/dj/dj_screen.dart';
import 'features/eq/eq_screen.dart';
import 'features/flyers/flyers_screen.dart';
import 'features/help/phone_guide_screen.dart';
import 'features/hubs/hubs_screen.dart';
import 'features/key_share/key_share_screen.dart';
import 'features/lessons/lessons_screen.dart';
import 'features/library/library_screen.dart';
import 'features/live/passport_screen.dart';
import 'features/live/record_log_screen.dart';
import 'features/live/year_live_screen.dart';
import 'features/log/log_screen.dart';
import 'features/mode/mode_pick_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/player/player_screen.dart';
import 'features/pogo/pogo_screen.dart';
import 'features/prep/prep_screen.dart';
import 'features/radio/radio_screen.dart';
import 'features/riff/riff_tree_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/song_list/song_list_screen.dart';
import 'features/stats/month_card_screen.dart';
import 'features/stats/stats_screen.dart';
import 'features/stats/stats_viewmodel.dart';
import 'features/taste/seed_bands_screen.dart';
import 'features/taste/taste_screen.dart';
import 'features/trivia/trivia_screen.dart';
import 'services/alarm_service.dart';
import 'services/app_log.dart';
import 'services/rock_history.dart';
import 'widgets/player_route.dart';
import 'features/friends/friends_screen.dart';
import 'widgets/liquid_glass.dart';

/// Todas las pantallas de la app y su dirección. Para abrir una:
/// `context.router` (ver lib/core/app_routes.dart).
///
/// Se crea uno por modo de música: al cambiar entre rock y Pulso la
/// navegación empieza de cero en Inicio.
GoRouter createRouter({
  required GlobalKey<NavigatorState> navigatorKey,
  required WidgetBuilder home,
}) =>
    GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: RoutePath.home,
      // Los enlaces del widget y de los accesos directos los atiende
      // MainShell; Android no decide en qué pantalla se abre la app.
      overridePlatformDefaultLocation: true,
      onException: (_, state, __) =>
          AppLog.w('rutas', 'No existe ${state.uri.path}'),
      extraCodec: ExtraKeeper(),
      routes: [
        _page(RoutePath.home, (c, _) => home(c), glass: false),
        GoRoute(
          path: RoutePath.player,
          pageBuilder: (_, s) => playerPage(
              s.pageKey, _extra<Rect>(s), const PlayerScreen()),
        ),
        _page(RoutePath.artist, (_, s) => ArtistScreen(name: _name(s)),
            ok: _hasName),
        _page(RoutePath.songList, (_, s) {
          final a = s.extra! as SongListArgs;
          return SongListScreen(
            title: a.title,
            subtitle: a.subtitle,
            colors: a.colors,
            stream: a.stream,
            songs: a.songs,
            onRemove: a.onRemove,
            onDeleteList: a.onDeleteList,
            emptyMessage: a.emptyMessage,
            playlistId: a.playlistId,
            onTune: a.onTune,
          );
        }, ok: _has<SongListArgs>),
        _page(RoutePath.artistMix, (_, s) => ArtistMixScreen(artist: _name(s)),
            ok: _hasName),
        _page(
            RoutePath.radio,
            (_, s) =>
                RadioScreen(initialQuery: s.uri.queryParameters['q'] ?? '')),
        _page(RoutePath.eq, (_, __) => const EqScreen()),
        _page(RoutePath.followed, (_, __) => const FollowedArtistsScreen()),
        _page(RoutePath.stats, (_, __) => const StatsScreen()),
        _page(RoutePath.friends, (_, s) =>
            FriendsScreen(code: s.uri.queryParameters['codigo'] ?? '')),
        _page(RoutePath.monthCard,
            (_, s) => MonthCardScreen(summary: s.extra! as MonthSummary),
            ok: _has<MonthSummary>, glass: false),

        // En vivo
        _page(RoutePath.liveHub, (_, __) => const LiveHubScreen()),
        _page<String>(
            RoutePath.concerts,
            (_, s) =>
                ConcertsScreen(focusBand: s.uri.queryParameters['banda'])),
        _page(RoutePath.prep, (_, s) {
          final a = s.extra! as PrepRouteArgs;
          return PrepScreen(band: a.band, concert: a.concert);
        }, ok: _has<PrepRouteArgs>),
        _page(RoutePath.passport, (_, __) => const PassportScreen()),
        _page(RoutePath.yearLive, (_, __) => const YearLiveScreen()),
        _page(RoutePath.flyers, (_, __) => const FlyersScreen()),
        _page(RoutePath.flyerConfirm,
            (_, s) => FlyerConfirmScreen(text: (s.extra! as FlyerRouteArgs).text),
            ok: _has<FlyerRouteArgs>),

        // Aprender
        _page(RoutePath.learnHub, (_, __) => const LearnHubScreen()),
        _page(RoutePath.lessons, (_, __) => const LessonsScreen()),
        _page(RoutePath.lesson,
            (_, s) => LessonScreen(lesson: s.extra! as Lesson),
            ok: _has<Lesson>),
        _page(RoutePath.trivia, (_, __) => const TriviaScreen()),

        // Laboratorio
        _page(RoutePath.labHub, (_, __) => const LabHubScreen()),
        _page(RoutePath.pogo, (_, __) => const PogoScreen()),
        _page(RoutePath.riffTree, (_, s) => RiffTreeScreen(artist: _name(s)),
            ok: _hasName),
        _page(RoutePath.ampTuner, (_, __) => const AmpTunerScreen()),
        _page(RoutePath.recordLog, (_, __) => const RecordLogScreen()),

        // Ajustes
        _page(RoutePath.settings, (_, __) => const SettingsHubScreen()),
        _page(RoutePath.musicMode, (_, __) => const MusicModeScreen()),
        _page(RoutePath.aiKeys, (_, __) => const AiSettingsScreen()),
        _page(RoutePath.keySend, (_, __) => const KeyShareSendScreen()),
        _page<bool>(
            RoutePath.keyReceive, (_, __) => const KeyShareReceiveScreen()),
        _page(RoutePath.taste, (_, __) => const TasteScreen()),
        _page<bool>(RoutePath.seedBands, (_, __) => const SeedBandsScreen(),
            dialog: true),
        _page(RoutePath.data, (_, __) => const DataSettingsScreen()),
        _page(RoutePath.phoneGuide, (_, __) => const PhoneGuideScreen()),
        _page(RoutePath.log, (_, __) => const LogScreen()),

        _page(RoutePath.alarmEdit,
            (_, s) => AlarmEditScreen(alarm: _extra<Alarm>(s))),
        _page(RoutePath.alarmRing,
            (_, s) => AlarmRingScreen(alarm: s.extra! as Alarm),
            ok: _has<Alarm>, dialog: true, glass: false),
        _page(RoutePath.onboarding, (_, __) => const OnboardingScreen(),
            dialog: true, glass: false),
      ],
    );

String _name(GoRouterState s) => s.uri.queryParameters['nombre'] ?? '';
bool _hasName(GoRouterState s) => _name(s).isNotEmpty;
bool _has<T>(GoRouterState s) => s.extra is T;
T? _extra<T extends Object>(GoRouterState s) =>
    s.extra is T ? s.extra! as T : null;

/// Una pantalla con la transición normal de la app. [ok]: ¿llegaron los
/// datos que necesita? Si no, va a Inicio en vez de fallar.
GoRoute _page<T>(
  String path,
  Widget Function(BuildContext, GoRouterState) build, {
  bool Function(GoRouterState)? ok,
  bool dialog = false,
  bool glass = true,
}) =>
    GoRoute(
      path: path,
      redirect: ok == null ? null : (_, s) => ok(s) ? null : RoutePath.home,
      pageBuilder: (c, s) => MaterialPage<T>(
        key: s.pageKey,
        name: path,
        fullscreenDialog: dialog,
        // Cristal: toda pantalla que se abre encima lleva el fondo vivo
        // (antes había que acordarse pantalla por pantalla y faltaban 25).
        child: glass ? GlassPage(child: build(c, s)) : build(c, s),
      ),
    );

/// go_router guarda la historia como texto, y los datos de las pantallas
/// (canciones, funciones) no se pueden escribir así. En su lugar se escribe
/// un número y se recuerda a qué dato corresponde mientras siga en uso.
class ExtraKeeper extends Codec<Object?, Object?> {
  final Map<int, WeakReference<Object>> _kept = {};
  final Expando<int> _ids = Expando<int>();
  int _next = 0;

  @override
  late final Converter<Object?, Object?> encoder = _Fn((o) {
    if (o == null) return null;
    _kept.removeWhere((_, r) => r.target == null);
    final id = _ids[o] ??= _next++;
    _kept[id] = WeakReference(o);
    return id;
  });

  @override
  late final Converter<Object?, Object?> decoder =
      _Fn((o) => o is int ? _kept[o]?.target : null);
}

class _Fn extends Converter<Object?, Object?> {
  const _Fn(this._f);
  final Object? Function(Object?) _f;
  @override
  Object? convert(Object? input) => _f(input);
}
