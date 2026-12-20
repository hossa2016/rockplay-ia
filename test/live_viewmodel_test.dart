import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/live/live_viewmodel.dart';

class _FakeLive implements LiveRepository {
  List<Stamp> stamps = const [];
  DateTime? askedSince;
  List<Discography> disc = const [];

  @override
  Future<List<Stamp>> passport() async => stamps;
  @override
  Future<({List<CountItem> top, int plays})> listenedSince(DateTime since,
      {int n = 5}) async {
    askedSince = since;
    return (top: const [CountItem('Soda Stereo', 40), CountItem('Aterciopelados', 12)], plays: 90);
  }

  @override
  DateTime now() => DateTime(2026, 12, 20);
  @override
  Future<List<Discography>> discographies() async => disc;
  @override
  List<String> badges(List<Discography> d) => d.isEmpty ? const [] : const ['Primer disco'];
}

void main() {
  const a = Stamp('Soda Stereo', 'Movistar Arena', 'Bogotá', '2026-03-07', 18, 7);
  const b = Stamp('soda stereo', 'Movistar Arena', 'Medellín', '2026-10-01', 0, -1);
  const c = Stamp('Metallica', '', 'Lima', '2025-11-20', 20, 0);
  late _FakeLive fake;
  late ProviderContainer cont;

  setUp(() {
    fake = _FakeLive()..stamps = const [a, b, c];
    cont = ProviderContainer(
        overrides: [liveRepositoryProvider.overrideWithValue(fake)]);
  });
  tearDown(() => cont.dispose());

  test('fecha bonita y resumen del pasaporte', () {
    expect(PassportLogic.pretty('2026-03-07'), '7 mar 2026');
    expect(PassportLogic.pretty('2026-13-07'), '7 13 2026');
    expect(PassportLogic.pretty('sin fecha'), 'sin fecha');
    // Bandas sin distinguir mayúsculas; lugares sin contar los vacíos.
    expect(PassportLogic.summary(const [a, b, c]), '3 conciertos · 2 bandas · 1 lugares');
    expect(PassportLogic.where(c), '20 nov 2025 · Lima');
    expect(PassportLogic.extra(a), '18 canciones · quiniela: 7 pts');
    expect(PassportLogic.extra(b), '');
  });

  test('tarjeta del pasaporte', () {
    final k = PassportLogic.card(const [a, c]);
    expect(k.title, '2 conciertos · 2 bandas');
    expect(k.lines, ['Soda Stereo · 7 mar 2026 · Movistar Arena', 'Metallica · 20 nov 2025']);
  });

  test('el pasaporte llega del repositorio', () async {
    expect(await cont.read(passportProvider.future), const [a, b, c]);
  });

  test('«Tu año en vivo» solo cuenta el año actual', () async {
    final y = await cont.read(yearLiveProvider.future);
    expect(y.year, 2026);
    expect(y.stamps, const [a, b]);
    expect(fake.askedSince, DateTime(2026));
    expect(y.points, 7);
    expect(y.cities, ['Bogotá', 'Medellín']);
    expect(y.plays, 90);
    expect(y.card.title, '2 conciertos');
    expect(y.card.text,
        'Mi 2026 en vivo según RockPlay IA: 2 conciertos y en repetición Soda Stereo.');
    expect(y.card.lines.last, 'Lo que más sonó: Soda Stereo, Aterciopelados');
  });

  test('bitácora: estantería con los discos completos e insignias', () async {
    fake.disc = const [
      Discography('Soda Stereo', [
        ShelfAlbum('Soda Stereo', 'Canción animal', '', 1990, 10, 10),
        ShelfAlbum('Soda Stereo', 'Signos', '', null, 3, 8),
      ]),
    ];
    final r = await cont.read(recordShelfProvider.future);
    expect(r.shelf.map((x) => x.title), ['Canción animal']);
    expect(r.title, 'Estantería: 1 disco completo');
    expect(r.badges, ['Primer disco']);
    expect(RecordShelf.header(r.discographies.first),
        'Soda Stereo · 69 % de la discografía');
    expect(RecordShelf.albumName(r.discographies.first.albums.first),
        'Canción animal (1990)');
  });
}
