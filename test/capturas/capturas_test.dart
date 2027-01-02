import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/data/repositories/catalog_repository.dart';
import 'package:rockplay/data/repositories/library_repository.dart';
import 'package:rockplay/data/repositories/library_tools.dart';
import 'package:rockplay/data/repositories/mode_repository.dart';
import 'package:rockplay/data/repositories/phone_repository.dart';
import 'package:rockplay/data/repositories/search_repository.dart';
import 'package:rockplay/data/repositories/song_list_repository.dart';
import 'package:rockplay/features/help/phone_guide_screen.dart';
import 'package:rockplay/features/library/library_screen.dart';
import 'package:rockplay/features/library/library_viewmodel.dart';
import 'package:rockplay/features/mode/mode_pick_screen.dart';
import 'package:rockplay/features/onboarding/onboarding_screen.dart';
import 'package:rockplay/features/onboarding/onboarding_viewmodel.dart';
import 'package:rockplay/features/search/search_screen.dart';
import 'package:rockplay/features/search/search_viewmodel.dart';
import 'package:rockplay/features/song_list/song_list_screen.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/app_style.dart';
import 'package:rockplay/services/music_mode.dart';
import 'package:rockplay/theme/app_theme.dart';
import 'package:rockplay/widgets/liquid_glass.dart';
import 'package:rockplay/widgets/state_views.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cargar_fuentes.dart';
import 'package:rockplay/data/repositories/concert_peek_repository.dart';

// Pruebas de capturas: dibujan cada pantalla y la comparan, píxel por píxel,
// con la imagen aprobada de `imagenes/`. Si algo cambia de aspecto sin
// querer, la prueba falla. Cómo aprobar un cambio: README, «Capturas».

const _songs = [
  ('Signos', 'Soda Stereo'),
  ('Afuera', 'Caifanes'),
  ('Lithium', 'Nirvana'),
  ('Lamento boliviano', 'Enanitos Verdes'),
  ('Paranoid Android', 'Radiohead'),
  ('Una canción con un título muy largo que no cabe en una sola línea', 'Aterciopelados'),
];

List<Song> _list() =>
    [for (final (t, a) in _songs) Song(title: t, artist: a, videoId: t)];

class _FakeList implements SongListRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakePhone implements PhoneRepository {
  @override
  Future<void> openAutostart() async {}
  @override
  Future<void> openBattery() async {}
}

class _FakeMode implements ModeRepository {
  @override
  final ValueNotifier<MusicMode> mode = ValueNotifier(MusicMode.rock);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeOnb implements OnboardingRepository {
  _FakeOnb(this.general);
  @override
  final bool general;
  @override
  String get appName => general ? 'Pulso' : 'RockPlay IA';
  @override
  Future<void> markSeen() async {}
}

class _MemHistory extends SearchHistoryStore {
  @override
  Future<List<String>> load() async => const ['Nirvana', 'Soda Stereo'];
  @override
  Future<void> save(List<String> l) async {}
}

class _FakeLib implements LibraryRepository {
  @override
  Future<List<Song>> favorites() async => _list();
  @override
  Future<List<Song>> history() async => _list().take(2).toList();
  @override
  Future<int> otherModeFavoritesCount() async => 3;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakePl implements PlaylistRepository {
  @override
  Future<List<Playlist>> all() async => [Playlist(id: 'a', name: 'Para correr')];
  @override
  Future<List<Playlist>> others() async => [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeCat implements CatalogRepository {
  @override
  Future<List<String>> personalArtists() async => const ['Nirvana'];
  @override
  List<String> get modeSeeds => const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _MemPins extends PinStore {
  @override
  Future<List<String>> load() async => const [];
  @override
  Future<void> save(List<String> l) async {}
}

/// Fondo de la app: el vivo en Cristal, liso en los demás estilos.
class _Backdrop extends StatelessWidget {
  const _Backdrop(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (context.look.glass)
          const LiquidBackdrop()
        else
          ColoredBox(color: context.palette.bg),
        child,
      ]);
}

/// El tema de la app. Botones y filtros usan la letra del teléfono sin
/// nombrarla; en las pruebas hay que decir cuál es o salen bloques.
ThemeData _theme() {
  final base = AppTheme.dark();
  final button = base.filledButtonTheme.style!;
  final label = button.textStyle!.resolve(const {})!;
  return base.copyWith(
    filledButtonTheme: FilledButtonThemeData(
      style: button.copyWith(
          textStyle:
              WidgetStatePropertyAll(label.copyWith(fontFamily: 'Roboto'))),
    ),
    chipTheme: base.chipTheme.copyWith(
        labelStyle:
            base.chipTheme.labelStyle!.copyWith(fontFamily: 'Roboto')),
  );
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO'), Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

/// Teléfono de prueba: 393×851 puntos, sin animaciones.
void _phone(WidgetTester t,
    {AppStyle style = AppStyle.clasico,
    MusicMode mode = MusicMode.rock,
    double text = 1}) {
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = const Size(393 * 2, 851 * 2);
  t.platformDispatcher.textScaleFactorTestValue = text;
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  AppStyleService.style.value = style;
  MusicModeService.mode.value = mode;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
    AppStyleService.style.value = AppStyle.clasico;
    MusicModeService.mode.value = MusicMode.rock;
  });
}

/// Espera las imágenes de la app y compara con `imagenes/[name].png`.
Future<void> _shot(WidgetTester t, String name) async {
  await t.pump(const Duration(milliseconds: 100));
  await t.pump(const Duration(seconds: 1));
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e, onError: (_, __) {});
    }
    for (final e in find.byType(DecoratedBox).evaluate()) {
      final d = (e.widget as DecoratedBox).decoration;
      if (d is BoxDecoration && d.image != null) {
        await precacheImage(d.image!.image, e, onError: (_, __) {});
      }
    }
  });
  await t.pump();
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('imagenes/$name.png'));
  // Cierra la pantalla y deja terminar los temporizadores pendientes (el
  // registro de errores guarda a los 15 segundos).
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 20));
}

Widget _songList() => ProviderScope(
      overrides: [songListRepositoryProvider.overrideWithValue(_FakeList())],
      child: _app(SongListScreen(
          title: 'Rock para la noche', subtitle: 'Hecha por ti', songs: _list())),
    );

Widget _search(MusicMode mode) => ProviderScope(
      overrides: [
        musicModeProvider.overrideWithValue(mode),
        favGenresProvider.overrideWithValue(const []),
        songSearchProvider.overrideWithValue((q) => Stream.value(_list())),
        artistLookupProvider.overrideWithValue((_) async => null),
        searchHistoryStoreProvider.overrideWithValue(_MemHistory()),
        suggestProvider.overrideWithValue((_) async => const []),
        concertPeekRepositoryProvider.overrideWithValue(_NoConcerts()),
        localHitsProvider.overrideWith((ref, q) => const []),
      ],
      child: _app(const _Backdrop(SearchScreen())),
    );

Widget _library() => ProviderScope(
      overrides: [
        musicModeProvider.overrideWithValue(MusicMode.rock),
        libraryRepositoryProvider.overrideWithValue(_FakeLib()),
        playlistRepositoryProvider.overrideWithValue(_FakePl()),
        catalogRepositoryProvider.overrideWithValue(_FakeCat()),
        pinStoreProvider.overrideWithValue(_MemPins()),
        libraryRevisionProvider.overrideWith((ref) => 0),
        libraryBumpProvider.overrideWithValue(() {}),
        followedArtistsProvider.overrideWith((ref) async => const []),
      ],
      child: _app(const _Backdrop(LibraryScreen())),
    );

class _NoConcerts implements ConcertPeekRepository {
  @override
  Future<int> myBandsWithConcerts() async => 0;
  @override
  Future<List<Concert>> forBand(String band, {int max = 3}) async => const [];
}

void main() {
  setUpAll(cargarFuentes);
  setUp(() => SharedPreferences.setMockInitialValues(
      {'help_tip_buscar_resultados': true}));

  // Los cuatro estilos en los dos modos, con la misma lista.
  for (final style in AppStyle.values) {
    for (final mode in MusicMode.values) {
      final m = mode == MusicMode.rock ? 'rock' : 'pulso';
      testWidgets('lista · ${style.name} · $m', (t) async {
        _phone(t, style: style, mode: mode);
        await t.pumpWidget(_songList());
        await _shot(t, 'lista_${style.name}_$m');
      });
    }
  }

  testWidgets('lista con la letra grande del sistema', (t) async {
    _phone(t, text: 1.6);
    await t.pumpWidget(_songList());
    await _shot(t, 'lista_letra_grande');
  });

  for (final (style, mode, name) in const [
    (AppStyle.clasico, MusicMode.rock, 'clasico_rock'),
    (AppStyle.cristal, MusicMode.rock, 'cristal_rock'),
    (AppStyle.clasico, MusicMode.general, 'clasico_pulso'),
  ]) {
    testWidgets('Buscar · $name', (t) async {
      _phone(t, style: style, mode: mode);
      await t.pumpWidget(_search(mode));
      await _shot(t, 'buscar_$name');
    });
  }

  testWidgets('Buscar: resultados', (t) async {
    _phone(t);
    await t.pumpWidget(_search(MusicMode.rock));
    await t.pump(const Duration(milliseconds: 50));
    await t.enterText(find.byType(TextField), 'rock');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump(const Duration(milliseconds: 400));
    await _shot(t, 'buscar_resultados');
  });

  for (final style in const [AppStyle.clasico, AppStyle.cristal]) {
    testWidgets('Mi música · ${style.name}', (t) async {
      _phone(t, style: style);
      await t.pumpWidget(_library());
      await _shot(t, 'mi_musica_${style.name}');
    });
  }

  testWidgets('Mi música › Listas · cristal', (t) async {
    _phone(t, style: AppStyle.cristal);
    await t.pumpWidget(_library());
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Listas'));
    await t.pump(const Duration(milliseconds: 600));
    await _shot(t, 'mi_musica_listas_cristal');
  });

  // Las pantallas que se abren encima (Ajustes, Artista, Radio,
  // Conciertos, Tus números) llevan el fondo vivo en Cristal.
  for (final style in const [AppStyle.clasico, AppStyle.cristal]) {
    testWidgets('pantalla secundaria · ${style.name}', (t) async {
      _phone(t, style: style);
      await t.pumpWidget(_app(GlassPage(
        child: Scaffold(
          appBar: AppBar(title: const Text('Ajustes')),
          body: ListView(children: [
            for (final s in const ['Estilo', 'Ecualizador', 'Claves de IA'])
              Card(child: ListTile(title: Text(s))),
          ]),
        ),
      )));
      expect(find.byType(LiquidBackdrop),
          style == AppStyle.cristal ? findsOneWidget : findsNothing);
      await _shot(t, 'secundaria_${style.name}');
    });
  }

  testWidgets('primera vez: elegir modo', (t) async {
    _phone(t);
    await t.pumpWidget(ProviderScope(
      overrides: [modeRepositoryProvider.overrideWithValue(_FakeMode())],
      child: _app(const ModePickScreen()),
    ));
    await _shot(t, 'elegir_modo');
  });

  for (final general in const [false, true]) {
    testWidgets('bienvenida · ${general ? 'pulso' : 'rock'}', (t) async {
      _phone(t, mode: general ? MusicMode.general : MusicMode.rock);
      await t.pumpWidget(ProviderScope(
        overrides: [
          onboardingRepositoryProvider.overrideWithValue(_FakeOnb(general)),
        ],
        child: _app(const OnboardingScreen()),
      ));
      await _shot(t, 'bienvenida_${general ? 'pulso' : 'rock'}');
    });
  }

  testWidgets('guía «Si la música se corta»', (t) async {
    _phone(t);
    await t.pumpWidget(ProviderScope(
      overrides: [phoneRepositoryProvider.overrideWithValue(_FakePhone())],
      child: _app(const PhoneGuideScreen()),
    ));
    await _shot(t, 'guia_telefono');
  });

  testWidgets('aviso sin conexión', (t) async {
    _phone(t);
    await t.pumpWidget(_app(Scaffold(
      body: StateMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Sin conexión',
        message: 'Revisa tu internet e inténtalo de nuevo.',
        actionLabel: 'Reintentar',
        onAction: () {},
        isError: true,
      ),
    )));
    await _shot(t, 'aviso_sin_conexion');
  });
}
