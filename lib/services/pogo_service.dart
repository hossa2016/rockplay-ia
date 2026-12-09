import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import '../widgets/playback_ui.dart';
import 'music_api_service.dart';
import 'alarm_service.dart';
import 'dj_voice.dart';
import 'playback_service.dart';
import 'app_log.dart';

/// «Pogo»: escuchar en grupo. El teléfono abre una página en el wifi; los
/// demás escanean el QR, buscan y agregan canciones a la cola (sin instalar
/// nada ni tener cuenta).
///
/// Seguridad: solo en la red wifi local, con un código aleatorio en la ruta,
/// máximo 3 canciones por invitado cada 10 minutos y se apaga al cerrar la
/// pantalla de Pogo.
class PogoService {
  PogoService._();
  static final PogoService instance = PogoService._();

  HttpServer? _srv;
  String _token = '';
  final ValueNotifier<String?> url = ValueNotifier<String?>(null);
  final ValueNotifier<List<String>> log = ValueNotifier<List<String>>(const []);
  final Map<String, List<int>> _byGuest = {};
  final Map<String, Song> _found = {};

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

  /// Enciende Pogo. Devuelve la dirección o null si no hay wifi.
  static const int _noteId = 799999;
  Future<String?>? _starting;

  /// Enciende Pogo (si ya se está encendiendo, espera ese mismo arranque).
  Future<String?> start() => _starting ??= _start().whenComplete(() => _starting = null);

  Future<String?> _start() async {
    if (_srv != null) return url.value;
    final ip = await _wifiIp();
    if (ip.isEmpty) return null;
    final r = Random.secure();
    // 16 caracteres (unos 82 bits): imposible de adivinar en un wifi público.
    _token = List.generate(16, (_) => r.nextInt(36).toRadixString(36)).join();
    final srv = await HttpServer.bind(InternetAddress(ip), 0);
    _srv = srv;
    // Solo las acciones reales (abrir, buscar, agregar) cuentan como uso;
    // el refresco automático de cada invitado no, para que se apague solo.
    srv.listen(_handle, onError: (_) {});
    _touch();
    url.value = 'http://$ip:${srv.port}/$_token';
    // Aviso fijo mientras está encendido (se ve fuera de la app).
    unawaited(AlarmService.instance.notify(_noteId, 'Pogo encendido',
        'Tus amigos pueden poner canciones. Toca para verlo o apagarlo.',
        route: 'go:pogo', ongoing: true));
    return url.value;
  }

  /// Se apaga solo tras 30 minutos sin que nadie lo use.
  Timer? _idle;
  void _touch() {
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 30), stop);
  }

  Future<void> stop() async {
    unawaited(AlarmService.instance.cancel(_noteId));
    _idle?.cancel();
    await _srv?.close(force: true);
    _srv = null;
    url.value = null;
    _byGuest.clear();
    _searches.clear();
    _found.clear();
  }

  /// Búsquedas: máximo 20 por minuto por invitado.
  final Map<String, List<int>> _searches = {};
  bool _searchAllowed(String guest) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final l = (_searches[guest] ?? [])..removeWhere((t) => now - t > 60 * 1000);
    _searches[guest] = l;
    if (l.length >= 20) return false;
    l.add(now);
    return true;
  }

  /// Nombre de invitado limpio (va a la pantalla y a la voz del locutor).
  static String cleanName(String raw) {
    var n = raw.replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '').trim();
    n = n.replaceAll(RegExp(r'\s+'), ' ');
    return n.length > 20 ? n.substring(0, 20) : n;
  }

  bool _allowed(String guest) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final l = (_byGuest[guest] ?? [])
      ..removeWhere((t) => now - t > 10 * 60 * 1000);
    _byGuest[guest] = l;
    return l.length < 3;
  }

  Future<void> _json(HttpResponse res, Object body, [int code = 200]) async {
    res.statusCode = code;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      final seg = req.uri.pathSegments;
      if (seg.isEmpty || seg.first != _token) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final guest = req.connectionInfo?.remoteAddress.address ?? '?';
      final action = seg.length > 1 ? seg[1] : '';
      if (action != 'state') _touch();
      if (action == '') {
        req.response.headers.contentType = ContentType.html;
        req.response.write(_page);
        await req.response.close();
      } else if (action == 'state') {
        final ui = PlaybackUi.instance;
        final i = ui.index.value ?? -1;
        final q = ui.queue.value;
        await _json(req.response, {
          'now': ui.song.value == null
              ? ''
              : '${ui.song.value!.artist} – ${ui.song.value!.title}',
          'next': [
            for (final s in q.skip(i + 1).take(8)) '${s.artist} – ${s.title}'
          ],
        });
      } else if (action == 'search') {
        final q = (req.uri.queryParameters['q'] ?? '').trim();
        if (q.isEmpty || q.length > 80) return await _json(req.response, []);
        if (!_searchAllowed(guest)) {
          return await _json(req.response, [], 429);
        }
        final res = (await MusicApiService().search(q)).take(8).toList();
        await _json(req.response, [
          for (final s in res)
            () {
              final id = '${s.artist}|${s.title}'.hashCode.toRadixString(36);
              _found[id] = s;
              if (_found.length > 300) _found.remove(_found.keys.first);
              return {'id': id, 't': s.title, 'a': s.artist};
            }()
        ]);
      } else if (action == 'add' && req.method == 'POST') {
        final id = req.uri.queryParameters['id'] ?? '';
        final name = cleanName(req.uri.queryParameters['n'] ?? '');
        final s = _found[id];
        if (s == null) return await _json(req.response, {'ok': false, 'msg': 'No la encontré'}, 400);
        if (!_allowed(guest)) {
          return await _json(req.response,
              {'ok': false, 'msg': 'Ya pusiste 3 canciones; espera unos minutos'}, 429);
        }
        _byGuest[guest]!.add(DateTime.now().millisecondsSinceEpoch);
        await PlaybackService.instance.queueAdd(s);
        final who = name.isEmpty ? 'Alguien' : name;
        if (name.isNotEmpty) DjVoice.instance.requested(s, who);
        log.value = ['$who puso ${s.artist} – ${s.title}', ...log.value].take(30).toList();
        await _json(req.response, {'ok': true});
      } else {
        req.response.statusCode = 404;
        await req.response.close();
      }
    } catch (err) {
      AppLog.w('pogo_service', err);
      try {
        req.response.statusCode = 500;
        await req.response.close();
      } catch (e) { AppLog.w('pogo_service', e); }
    }
  }

  static const String _page = '''<!doctype html><html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Pogo · RockPlay IA</title>
<style>body{font-family:system-ui,sans-serif;background:#0b0b0d;color:#f2f2f2;margin:0;padding:16px;max-width:560px;margin:auto}
h1{font-size:22px;margin:4px 0}input,button{font:inherit;border-radius:12px;border:1px solid #444;padding:12px}
input{width:100%;box-sizing:border-box;background:#18181c;color:#fff}button{background:#e5332e;color:#fff;border:0;min-height:44px}
.row{display:flex;gap:8px;align-items:center;justify-content:space-between;padding:10px 0;border-bottom:1px solid #222}
.dim{color:#b0b0b8;font-size:14px}#now{font-weight:700}</style></head><body>
<h1>Pogo</h1><p class="dim">Sonando: <span id="now">…</span></p>
<label for="n" class="dim">Tu nombre (opcional)</label><input id="n" maxlength="20">
<p></p><label for="q" class="dim">Busca una canción</label>
<form id="f"><input id="q" placeholder="Banda o canción" autocomplete="off"></form>
<div id="r"></div><h2 style="font-size:16px">Lo que sigue</h2><div id="next" class="dim"></div><p id="msg"></p>
<script>
const base=location.pathname.replace(/\\/\$/,'');
function esc(s){return s.replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]))}
async function state(){try{const j=await (await fetch(base+'/state')).json();
document.getElementById('now').textContent=j.now||'nada';
document.getElementById('next').innerHTML=j.next.map(esc).join('<br>')}catch(e){}}
document.getElementById('f').onsubmit=async e=>{e.preventDefault();
const q=document.getElementById('q').value;const j=await (await fetch(base+'/search?q='+encodeURIComponent(q))).json();
document.getElementById('r').innerHTML=j.map(s=>'<div class="row"><span>'+esc(s.a)+' – '+esc(s.t)+'</span><button data-id="'+s.id+'">Agregar</button></div>').join('')||'<p class="dim">Sin resultados</p>'};
document.getElementById('r').onclick=async e=>{const id=e.target.dataset.id;if(!id)return;
const n=document.getElementById('n').value;const r=await fetch(base+'/add?id='+id+'&n='+encodeURIComponent(n),{method:'POST'});
const j=await r.json();document.getElementById('msg').textContent=j.ok?'¡Agregada a la cola!':(j.msg||'No se pudo');state()};
state();setInterval(state,5000);
</script></body></html>''';
}
