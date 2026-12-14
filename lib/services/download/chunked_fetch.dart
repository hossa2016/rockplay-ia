import 'package:http/http.dart' as http;

import '../app_log.dart';
import '../stream_resolver.dart';

/// Baja un audio por partes de 1 MB, con reintentos. Separado de
/// DownloadService (misma lógica de antes) para poder probarlo con un
/// internet de mentira.
class ChunkedFetch {
  ChunkedFetch._();

  static const int chunk = 1024 * 1024;

  /// Baja [first] y va pasando cada parte a [write]. Devuelve los bytes
  /// bajados. [renew] pide una dirección nueva cuando YouTube vence la
  /// actual (403/410). [checkCancel] lanza si se canceló. Lanza un texto
  /// para el usuario si no se pudo.
  static Future<int> run({
    required http.Client client,
    required ResolvedStream first,
    required Future<ResolvedStream> Function() renew,
    required void Function(List<int> bytes) write,
    required void Function() checkCancel,
    void Function(double progress)? onProgress,
    int chunkSize = chunk,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    var rs = first;
    var got = 0;
    int? total = int.tryParse(rs.uri.queryParameters['clen'] ?? '');
    // En los servidores de YouTube la parte va en la dirección («&range=»):
    // así no frenan la descarga a la velocidad de reproducción, que era lo
    // que la dejaba «descargando» sin avanzar.
    var fails = 0;
    while (total == null || got < total) {
      checkCancel();
      var end = got + chunkSize - 1;
      if (total != null && end >= total) end = total - 1;
      final gv = rs.uri.host.contains('googlevideo');
      final uri = gv
          ? rs.uri.replace(queryParameters: {
              ...rs.uri.queryParameters,
              'range': '$got-$end',
            })
          : rs.uri;
      final headers = <String, String>{
        ...rs.headers,
        if (!gv) 'Range': 'bytes=$got-$end',
      };
      http.Response res;
      try {
        res = await client.get(uri, headers: headers).timeout(timeout);
      } catch (err) {
        AppLog.w('download_service', err);
        if (++fails > 3) throw 'Se cortó la conexión. Prueba de nuevo.';
        continue;
      }
      if (res.statusCode == 403 || res.statusCode == 410) {
        // Dirección vencida: se pide una nueva y se sigue donde iba.
        if (++fails > 3) {
          throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
        }
        rs = await renew();
        total ??= int.tryParse(rs.uri.queryParameters['clen'] ?? '');
        continue;
      }
      if (res.statusCode != 200 && res.statusCode != 206) {
        throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
      }
      final cr = res.headers['content-range'];
      if (total == null && cr != null && cr.contains('/')) {
        total = int.tryParse(cr.split('/').last);
      }
      final bytes = res.bodyBytes;
      if (bytes.isEmpty) break;
      // Respuesta completa sin partes (otro servidor): es el archivo entero.
      // Si el servidor no hizo caso a la parte y mandó todo, se termina
      // ahí (antes podía repetir el archivo entero sin fin).
      final whole =
          (!gv && res.statusCode == 200) || bytes.length > chunkSize * 1.5;
      write(bytes);
      got += bytes.length;
      fails = 0;
      if (total != null && total > 0) {
        onProgress?.call((got / total).clamp(0.0, 1.0));
      }
      if (whole) break;
      if (total == null && bytes.length < chunkSize) break;
    }
    return got;
  }
}
