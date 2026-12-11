import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:multicast_dns/multicast_dns.dart';

import '../models/song.dart';
import 'download_service.dart';
import 'app_log.dart';

/// Un Chromecast encontrado en el wifi.
class CastDevice {
  final String name;
  final String host;
  final int port;
  const CastDevice(this.name, this.host, this.port);
}

/// Lo que está sonando en el Chromecast.
class CastNow {
  final String device;
  final String title;
  final String subtitle;
  final bool playing;
  final bool live;
  const CastNow(this.device, this.title, this.subtitle,
      {this.playing = true, this.live = false});
}

/// Manda la radio y tus canciones guardadas (MP3 y descargadas) al
/// Chromecast, con su cola. Las de YouTube no se pueden: YouTube no deja
/// pasar su reproductor; para esas está «Ver en la TV».
///
/// Habla el idioma del Chromecast directamente (conexión segura al puerto
/// 8009 y mensajes de Google Cast), sin librerías externas que puedan
/// quedar viejas.
class CastService {
  CastService._();
  static final CastService instance = CastService._();

  static const _channel = MethodChannel('rockplay/capture');
  static const _nsConn = 'urn:x-cast:com.google.cast.tp.connection';
  static const _nsBeat = 'urn:x-cast:com.google.cast.tp.heartbeat';
  static const _nsRecv = 'urn:x-cast:com.google.cast.receiver';
  static const _nsMedia = 'urn:x-cast:com.google.cast.media';

  /// Reproductor estándar de Google (sirve para audio y radio).
  static const _appId = 'CC1AD845';

  final ValueNotifier<CastNow?> now = ValueNotifier<CastNow?>(null);

  SecureSocket? _sock;
  final _buf = BytesBuilder();
  Timer? _beat;
  String? _transport;
  int? _mediaSession;
  int _reqId = 1;
  String _deviceName = '';
  Completer<void>? _ready;

  // Cola de canciones guardadas que suena en el Chromecast.
  List<(Song, String)> _queue = const [];
  int _index = 0;
  HttpServer? _server;
  String _ip = '';
  /// Secreto aleatorio en la ruta: solo quien recibió el enlace (el
  /// Chromecast) puede pedir los archivos.
  String _token = '';

  bool get active => now.value != null;

  // ---------------- Buscar aparatos ----------------

  /// Busca Chromecast en el wifi durante [wait].
  Future<List<CastDevice>> discover(
      {Duration wait = const Duration(seconds: 4)}) async {
    final found = <String, CastDevice>{};
    try {
      await _channel.invokeMethod('multicast', {'on': true});
    } catch (e) { AppLog.w('cast_service', e); }
    final client = MDnsClient();
    try {
      await client.start();
      final end = DateTime.now().add(wait);
      await for (final ptr in client
          .lookup<PtrResourceRecord>(
              ResourceRecordQuery.serverPointer('_googlecast._tcp.local'))
          .timeout(wait, onTimeout: (s) => s.close())) {
        if (DateTime.now().isAfter(end)) break;
        try {
          final srv = await client
              .lookup<SrvResourceRecord>(
                  ResourceRecordQuery.service(ptr.domainName))
              .first
              .timeout(const Duration(seconds: 2));
          final ip = await client
              .lookup<IPAddressResourceRecord>(
                  ResourceRecordQuery.addressIPv4(srv.target))
              .first
              .timeout(const Duration(seconds: 2));
          var name = ptr.domainName.split('._googlecast').first;
          try {
            final txt = await client
                .lookup<TxtResourceRecord>(
                    ResourceRecordQuery.text(ptr.domainName))
                .first
                .timeout(const Duration(seconds: 2));
            for (final line in txt.text.split('\n')) {
              if (line.startsWith('fn=')) name = line.substring(3);
            }
          } catch (e) { AppLog.w('cast_service', e); }
          final host = ip.address.address;
          found[host] = CastDevice(name, host, srv.port);
        } catch (e) { AppLog.w('cast_service', e); }
      }
    } catch (e) { AppLog.w('cast_service', e); } finally {
      client.stop();
      try {
        await _channel.invokeMethod('multicast', {'on': false});
      } catch (e) { AppLog.w('cast_service', e); }
    }
    return found.values.toList();
  }

  // ---------------- Conexión ----------------

  /// Último paso al que llegó la conexión (para explicar si falla).
  String lastStep = '';

  /// «Quién soy»: los Chromecast con Google TV nuevos lo piden al saludar.
  static const Map<String, dynamic> _connectMsg = {
    'type': 'CONNECT',
    'origin': <String, dynamic>{},
    'userAgent': 'RockPlay',
    'senderInfo': {
      'sdkType': 2,
      'version': '15.605.1.3',
      'browserVersion': '44.0.2403.30',
      'platform': 4,
      'systemVersion': 'Android',
      'connectionType': 1,
    },
  };

  Future<void> _connect(CastDevice d) async {
    if (_sock != null && _deviceName == d.name && _transport != null) return;
    await stop(silent: true);
    _deviceName = d.name;
    lastStep = 'abrir la conexión con ${d.host}:${d.port}';
    _sock = await SecureSocket.connect(d.host, d.port,
        onBadCertificate: (_) => true, // el Chromecast usa su propio certificado
        timeout: const Duration(seconds: 8));
    _sock!.listen(_onData, onDone: _onClosed, onError: (_) => _onClosed());
    lastStep = 'saludar al Chromecast';
    _send(_nsConn, 'receiver-0', _connectMsg);
    _beat = Timer.periodic(const Duration(seconds: 5), (_) {
      _send(_nsBeat, 'receiver-0', {'type': 'PING'});
    });
    _ready = Completer<void>();
    lastStep = 'abrir el reproductor en la TV';
    _send(_nsRecv, 'receiver-0',
        {'type': 'LAUNCH', 'appId': _appId, 'requestId': _reqId++});
    // Si el aviso de «ya abrí» se pierde, se pregunta cada 2 s.
    final ask = Timer.periodic(const Duration(seconds: 2), (_) {
      _send(_nsRecv, 'receiver-0',
          {'type': 'GET_STATUS', 'requestId': _reqId++});
    });
    try {
      await _ready!.future.timeout(const Duration(seconds: 20));
      lastStep = 'listo';
    } catch (err) {
      AppLog.w('cast_service', err);
      // Sin respuesta: no dejar vivos el socket ni el PING cada 5 s.
      await stop(silent: true);
      rethrow;
    } finally {
      ask.cancel();
    }
  }

  void _onClosed() {
    _beat?.cancel();
    _beat = null;
    _sock = null;
    _transport = null;
    _mediaSession = null;
    now.value = null;
  }

  // Mensaje de Google Cast: 4 bytes de largo + mensaje protobuf.
  void _send(String ns, String dest, Map<String, dynamic> payload) {
    final s = _sock;
    if (s == null) return;
    final body = _encode('sender-0', dest, ns, jsonEncode(payload));
    final len = ByteData(4)..setUint32(0, body.length);
    s.add([...len.buffer.asUint8List(), ...body]);
  }

  static List<int> _varint(int v) {
    final out = <int>[];
    while (v > 0x7f) {
      out.add((v & 0x7f) | 0x80);
      v >>= 7;
    }
    out.add(v);
    return out;
  }

  static List<int> _str(int field, String v) {
    final b = utf8.encode(v);
    return [(field << 3) | 2, ..._varint(b.length), ...b];
  }

  static List<int> _encode(String src, String dst, String ns, String json) => [
        0x08, 0x00, // versión del protocolo
        ..._str(2, src),
        ..._str(3, dst),
        ..._str(4, ns),
        0x28, 0x00, // contenido de texto
        ..._str(6, json),
      ];

  void _onData(Uint8List data) {
    _buf.add(data);
    var bytes = _buf.takeBytes();
    while (bytes.length >= 4) {
      final len = ByteData.sublistView(bytes, 0, 4).getUint32(0);
      if (bytes.length < 4 + len) break;
      _handle(bytes.sublist(4, 4 + len));
      bytes = bytes.sublist(4 + len);
    }
    _buf.add(bytes);
  }

  /// Lee el mensaje protobuf: solo hacen falta el canal y el texto.
  void _handle(List<int> m) {
    var i = 0;
    String ns = '', json = '';
    while (i < m.length) {
      final key = m[i++];
      final field = key >> 3, type = key & 7;
      if (type == 0) {
        while (m[i++] & 0x80 != 0) {}
      } else if (type == 2) {
        var len = 0, shift = 0;
        while (true) {
          final b = m[i++];
          len |= (b & 0x7f) << shift;
          if (b & 0x80 == 0) break;
          shift += 7;
        }
        final v = utf8.decode(m.sublist(i, i + len), allowMalformed: true);
        i += len;
        if (field == 4) ns = v;
        if (field == 6) json = v;
      } else {
        return;
      }
    }
    if (json.isEmpty) return;
    Map<String, dynamic> p;
    try {
      p = jsonDecode(json) as Map<String, dynamic>;
    } catch (err) {
      AppLog.w('cast_service', err);
      return;
    }
    final type = p['type'];
    if (ns == _nsBeat && type == 'PING') {
      _send(_nsBeat, 'receiver-0', {'type': 'PONG'});
    } else if (ns == _nsRecv && type == 'LAUNCH_ERROR') {
      lastStep = 'abrir el reproductor (la TV respondió: ${p['reason'] ?? 'error'})';
    } else if (ns == _nsRecv && type == 'RECEIVER_STATUS') {
      final apps = (p['status']?['applications'] as List?) ?? const [];
      final ours = apps.cast<Map>().where((a) => a['appId'] == _appId);
      if (ours.isNotEmpty && _transport == null) {
        _transport = '${ours.first['transportId']}';
        _send(_nsConn, _transport!, _connectMsg);
        if (!(_ready?.isCompleted ?? true)) _ready!.complete();
      } else if (ours.isEmpty && _transport != null) {
        // Alguien cerró el reproductor en la TV.
        _onClosed();
        stop(silent: true);
      }
    } else if (ns == _nsMedia && type == 'MEDIA_STATUS') {
      final st = (p['status'] as List?) ?? const [];
      if (st.isEmpty) return;
      final s = st.first as Map;
      _mediaSession = (s['mediaSessionId'] as num?)?.toInt() ?? _mediaSession;
      final state = s['playerState'];
      final cur = now.value;
      if (cur != null && (state == 'PLAYING' || state == 'PAUSED')) {
        now.value = CastNow(cur.device, cur.title, cur.subtitle,
            playing: state == 'PLAYING', live: cur.live);
      }
      // Terminó la canción: sigue la próxima de la cola.
      if (state == 'IDLE' && s['idleReason'] == 'FINISHED') next();
    }
  }

  // ---------------- Qué suena ----------------

  /// Radio en vivo.
  Future<void> castRadio(CastDevice d, String url, String name) async {
    await _connect(d);
    _queue = const [];
    _load(url, name, 'Radio en vivo', live: true);
  }

  /// Canciones guardadas en el teléfono, desde [start].
  Future<int> castSongs(CastDevice d, List<Song> songs, int start) async {
    final dl = DownloadService.instance;
    final q = <(Song, String)>[];
    var at = 0;
    for (var i = 0; i < songs.length; i++) {
      final f = dl.fileFor(songs[i]);
      if (f == null) continue;
      if (i == start) at = q.length;
      q.add((songs[i], f));
    }
    if (q.isEmpty) return 0;
    // Primero la conexión: _connect cierra lo anterior (también el
    // servidor), y antes dejaba sin servidor el primer intento.
    await _connect(d);
    await _startServer();
    _queue = q;
    _index = at;
    _loadQueued();
    return q.length;
  }

  void _loadQueued() {
    if (_index < 0 || _index >= _queue.length) return;
    final (s, _) = _queue[_index];
    final ext = _queue[_index].$2.split('.').last.toLowerCase();
    final url = 'http://$_ip:${_server!.port}/c/$_token/$_index.$ext';
    _load(url, s.title, s.artist, type: ext == 'mp3' ? 'audio/mpeg' : 'audio/mp4');
  }

  void _load(String url, String title, String subtitle,
      {bool live = false, String type = 'audio/mpeg'}) {
    final t = _transport;
    if (t == null) return;
    _send(_nsMedia, t, {
      'type': 'LOAD',
      'requestId': _reqId++,
      'autoplay': true,
      'media': {
        'contentId': url,
        'contentType': type,
        'streamType': live ? 'LIVE' : 'BUFFERED',
        'metadata': {
          'metadataType': 3, // música
          'title': title,
          'artist': subtitle,
        },
      },
    });
    now.value = CastNow(_deviceName, title, subtitle, live: live);
  }

  void _media(String type) {
    final t = _transport, id = _mediaSession;
    if (t == null || id == null) return;
    _send(_nsMedia, t,
        {'type': type, 'mediaSessionId': id, 'requestId': _reqId++});
  }

  void toggle() => _media(now.value?.playing == true ? 'PAUSE' : 'PLAY');

  void next() {
    if (_index + 1 < _queue.length) {
      _index++;
      _loadQueued();
    }
  }

  bool get hasNext => _index + 1 < _queue.length;

  /// Deja de mandar al Chromecast (y cierra su reproductor).
  Future<void> stop({bool silent = false}) async {
    try {
      if (_transport != null) {
        _send(_nsRecv, 'receiver-0', {'type': 'STOP', 'requestId': _reqId++});
      }
    } catch (e) { AppLog.w('cast_service', e); }
    _beat?.cancel();
    _beat = null;
    try {
      await _sock?.close();
    } catch (e) { AppLog.w('cast_service', e); }
    _sock = null;
    _transport = null;
    _mediaSession = null;
    _queue = const [];
    if (!silent) now.value = null;
    await _server?.close(force: true);
    _server = null;
  }

  // ---------------- Servidor de archivos ----------------

  /// El Chromecast pide tus MP3 al teléfono por el wifi (solo los de la
  /// cola, solo mientras se manda).
  Future<void> _startServer() async {
    _ip = await _wifiIp();
    // Sin la IP del wifi no se abre nada: antes escuchaba en todas las
    // redes del teléfono (también los datos móviles).
    if (_ip.isEmpty) throw StateError('sin wifi');
    if (_server != null) return;
    final rnd = Random.secure();
    _token = List.generate(24, (_) => rnd.nextInt(16).toRadixString(16)).join();
    // Solo en la IP del wifi (no en todas las redes del teléfono).
    final srv = await HttpServer.bind(InternetAddress(_ip), 0);
    _server = srv;
    srv.listen((req) async {
     try {
      final m = RegExp(r'^/c/([0-9a-f]+)/(\d+)\.').firstMatch(req.uri.path);
      final ok = m != null && m.group(1) == _token;
      final i = ok ? int.parse(m.group(2)!) : -1;
      if (i < 0 || i >= _queue.length) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final f = File(_queue[i].$2);
      if (!f.existsSync()) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final len = f.lengthSync();
      final res = req.response;
      res.headers
        ..set('Access-Control-Allow-Origin', '*')
        ..set('Accept-Ranges', 'bytes')
        ..contentType = ContentType('audio',
            _queue[i].$2.toLowerCase().endsWith('.mp3') ? 'mpeg' : 'mp4');
      // Pedazos (el Chromecast los pide para adelantar).
      final range = req.headers.value('range');
      var start = 0, end = len - 1;
      final r = range == null
          ? null
          : RegExp(r'bytes=(\d*)-(\d*)').firstMatch(range);
      if (r != null) {
        final a = r.group(1)!, b = r.group(2)!;
        if (a.isEmpty && b.isNotEmpty) {
          // «bytes=-N»: los últimos N bytes.
          start = (len - int.parse(b)).clamp(0, len - 1);
        } else {
          if (a.isNotEmpty) start = int.parse(a);
          if (b.isNotEmpty) end = int.parse(b);
        }
        if (end >= len) end = len - 1;
        if (start < 0 || start > end || start >= len) {
          res.statusCode = 416;
          res.headers.set('Content-Range', 'bytes */$len');
          await res.close();
          return;
        }
        res.statusCode = 206;
        res.headers.set('Content-Range', 'bytes $start-$end/$len');
      }
      res.contentLength = end - start + 1;
      try {
        await res.addStream(f.openRead(start, end + 1));
      } catch (e) { AppLog.w('cast_service', e); }
      await res.close();
     } catch (err) {
      AppLog.w('cast_service', err);
      try {
        req.response.statusCode = 500;
        await req.response.close();
      } catch (e) { AppLog.w('cast_service', e); }
     }
    });
  }

  static Future<String> _wifiIp() async {
    for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in ni.addresses) {
        final ip = a.address;
        if (ip.startsWith('192.168.') ||
            ip.startsWith('10.') ||
            RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip)) {
          return ip;
        }
      }
    }
    return '';
  }
}
