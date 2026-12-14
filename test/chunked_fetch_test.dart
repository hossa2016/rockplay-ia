import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rockplay/services/download/chunked_fetch.dart';
import 'package:rockplay/services/stream_resolver.dart';

ResolvedStream _rs(String url) => ResolvedStream(
    uri: Uri.parse(url),
    headers: const {},
    expiresAt: DateTime(2100),
    source: 'yt:test:audio-mp4');

/// Archivo de mentira de 10 bytes, servido por partes de 4.
const _file = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

http.Response _part(http.Request req) {
  final r = req.url.queryParameters['range']!.split('-');
  final a = int.parse(r[0]);
  final b = int.parse(r[1]);
  return http.Response.bytes(_file.sublist(a, b + 1), 206);
}

Future<(int, List<int>)> _run(MockClient c,
    {Future<ResolvedStream> Function()? renew, void Function()? cancel}) async {
  final out = <int>[];
  final got = await ChunkedFetch.run(
    client: c,
    first: _rs('https://x.googlevideo.com/a?clen=10'),
    renew: renew ?? () async => _rs('https://y.googlevideo.com/b?clen=10'),
    write: out.addAll,
    checkCancel: cancel ?? () {},
    chunkSize: 4,
    timeout: const Duration(seconds: 1),
  );
  return (got, out);
}

void main() {
  test('baja el archivo completo por partes', () async {
    var calls = 0;
    final r = await _run(MockClient((req) async {
      calls++;
      return _part(req);
    }));
    expect(r.$1, 10);
    expect(r.$2, _file);
    expect(calls, 3);
  });

  test('si se corta la conexión, reintenta y sigue donde iba', () async {
    var n = 0;
    final r = await _run(MockClient((req) async {
      if (++n == 2) throw http.ClientException('se cortó');
      return _part(req);
    }));
    expect(r.$2, _file);
  });

  test('si el enlace vence (403), pide uno nuevo y sigue', () async {
    var renewed = 0;
    final r = await _run(
      MockClient((req) async {
        if (req.url.host.startsWith('x') && req.url.queryParameters['range'] != '0-3') {
          return http.Response('vencido', 403);
        }
        return _part(req);
      }),
      renew: () async {
        renewed++;
        return _rs('https://y.googlevideo.com/b?clen=10');
      },
    );
    expect(renewed, 1);
    expect(r.$2, _file);
  });

  test('tras 4 cortes seguidos se rinde con un mensaje claro', () async {
    expect(
        () => _run(MockClient((req) async => throw http.ClientException('x'))),
        throwsA('Se cortó la conexión. Prueba de nuevo.'));
  });

  test('cancelar a la mitad detiene la descarga', () async {
    var parts = 0;
    expect(
      () => _run(
        MockClient((req) async {
          parts++;
          return _part(req);
        }),
        cancel: () {
          if (parts >= 1) throw 'cancelada';
        },
      ),
      throwsA('cancelada'),
    );
  });

  test('un servidor que manda todo de una vez no se repite', () async {
    final out = <int>[];
    final got = await ChunkedFetch.run(
      client: MockClient((req) async => http.Response.bytes(_file, 200)),
      first: _rs('https://otro.servidor.com/audio'),
      renew: () async => _rs('https://otro.servidor.com/audio'),
      write: out.addAll,
      checkCancel: () {},
      chunkSize: 4,
    );
    expect(got, 10);
    expect(out, _file);
  });
}
