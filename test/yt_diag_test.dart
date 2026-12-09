import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() {
  test('diagnostico busqueda YouTube', () async {
    final yt = YoutubeExplode();
    for (final q in ['Queensryche Eyes of a Stranger', 'Metallica One official audio']) {
      try {
        final r = await yt.search.search(q);
        // ignore: avoid_print
        print('DIAG $q -> ${r.length}');
        // ignore: avoid_print
        for (final v in r.take(3)) print('DIAG   ${v.id} ${v.title} | ${v.author}');
      } catch (e) {
        // ignore: avoid_print
        print('DIAG $q ERROR $e');
      }
    }
    yt.close();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
