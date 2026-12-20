import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/artist/artist_viewmodel.dart';

Concert _c(String city, DateTime? d) =>
    Concert(band: 'Aterciopelados', city: city, venue: 'X', date: d);

void main() {
  final now = DateTime(2026, 12, 20, 18);

  test('«Toca pronto en…»: salta los pasados, hoy cuenta', () {
    expect(ArtistLogic.soonText([_c('Cali', DateTime(2026, 12, 1)), _c('Bogotá', DateTime(2026, 12, 20, 9))], now),
        'Toca pronto en Bogotá · 20/12/2026');
    expect(ArtistLogic.soonText([_c('', null)], now), 'Toca pronto en Colombia');
    expect(ArtistLogic.soonText([_c('Cali', DateTime(2026, 11, 1))], now), isNull);
    expect(ArtistLogic.soonText(const [], now), isNull);
  });

  test('subtítulo del disco', () {
    expect(ArtistLogic.albumSubtitle('Soda Stereo', const AlbumInfo('1', 'Signos', '', 1986)),
        'Soda Stereo · 1986');
    expect(ArtistLogic.albumSubtitle('Soda Stereo', const AlbumInfo('1', 'Signos', '', null)),
        'Soda Stereo');
  });
}
