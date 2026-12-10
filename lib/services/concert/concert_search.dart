part of '../concert_service.dart';

/// Búsqueda de conciertos: Tavily, Apify (Instagram) y organización con IA.
extension _ConcertSearch on ConcertService {
  /// Busca por grupos, en orden de prioridad, y ordena cada grupo por
  /// separado: así una respuesta larga no se corta y lo importante (tus
  /// bandas, escenarios grandes, tus bares) nunca queda al final.
  Future<List<Concert>> _viaTavily(String key, String from, String to) async {
    final now = DateTime.now();
    final y1 = now.year;
    final y2 = y1 + 1;
    final mes = kMonthsLong[now.month - 1].toLowerCase();
    var favs = <String>[];
    try {
      // Radar: las 10 primeras de tus bandas (seguidas, más escuchadas y
      // favoritas) se buscan una por una en cada actualización (cada 3 días).
      favs = (await RadarService.instance.bands())
          .where((e) => e.trim().isNotEmpty)
          .take(10)
          .toList();
    } catch (e) { AppLog.w('concert_service', e); }

    Map<String, dynamic> q(String text, [int n = 6]) =>
        {'query': text, 'max_results': n};
    final g = MusicModeService.general;
    final groups = <MapEntry<String, List<Map<String, dynamic>>>>[
      if (g) ...[
        MapEntry('Tus artistas', [
          for (final a in favs) q('$a concierto Colombia $y1 $y2', 4),
        ]),
        MapEntry('Escenarios grandes', [
          q('Vive Claro Bogotá conciertos $y2'),
          q('Movistar Arena Bogotá conciertos $y2'),
          q('Estadio Atanasio Girardot Medellín concierto $y2'),
          {
            ...q('conciertos Colombia $y1 $y2 boletas', 8),
            'include_domains': Concert.ticketSites,
          },
        ]),
        MapEntry('Géneros', [
          q('conciertos de pop en Colombia $y1 $y2'),
          q('conciertos de salsa en Colombia $y1 $y2'),
          q('conciertos de reguetón y urbano Colombia $y1 $y2'),
          q('conciertos de vallenato $y1 $y2'),
          q('conciertos de rock en Colombia $y1 $y2'),
          q('conciertos de música electrónica Colombia $y1 $y2'),
          q('conciertos de jazz y música clásica Colombia $y1 $y2'),
        ]),
        MapEntry('Medellín', [
          q('agenda de conciertos Medellín $mes $y1'),
          q('conciertos Medellín $y1 $y2'),
        ]),
        MapEntry('Festivales', [
          q('festivales de música Colombia $y2 cartel confirmado'),
          q('artistas internacionales gira Colombia $y2 boletas'),
        ]),
      ] else ...[
      MapEntry('Tus bandas', [
        for (final a in favs) q('$a concierto Colombia $y1 $y2', 4),
      ]),
      MapEntry('Escenarios grandes', [
        q('Vive Claro Bogotá conciertos $y2'),
        q('Movistar Arena Bogotá conciertos $y2 rock metal'),
        q('gira Sudamérica $y2 Bogotá confirmado rock metal'),
        {
          ...q('concierto rock metal Colombia $y1 $y2', 8),
          'include_domains': Concert.ticketSites,
        },
      ]),
      MapEntry('Bares de Medellín', [
        for (final b in barNames) q('"$b" Medellín rock', 4),
        {
          ...q('rock bar Medellín $mes $y1', 8),
          'include_domains': const [
            'eventbrite.co',
            'eventbrite.com',
            'passline.com',
            'tuboleta.com',
          ],
        },
        q('toques de rock en bares de Medellín $mes $y1'),
      ]),
      MapEntry('Agendas de Medellín', const [
        {
          'extract': [
            'https://www.eventworld.com/medellin/concerts/rock',
            'https://www.bandsintown.com/c/medellin-colombia',
            'https://www.songkick.com/metro-areas/28331-colombia-medellin',
          ],
        },
      ]),
      MapEntry('Medellín', [
        q('agenda conciertos rock punk metal Medellín $mes $y1'),
        q('conciertos rock Medellín $y1 $y2'),
      ]),
      MapEntry('Géneros', [
        q('conciertos de rock en Colombia $y1 $y2'),
        q('conciertos de metal en Colombia $y1 $y2'),
        q('conciertos punk hardcore ska Colombia $y1 $y2'),
        q('conciertos grunge rock alternativo indie Colombia $y1 $y2'),
        q('rock en español gira Colombia $y1 $y2'),
      ]),
      MapEntry('Festivales', [
        q('festivales de rock Colombia $y2 cartel confirmado'),
        q('bandas internacionales de rock gira Colombia $y2 boletas'),
      ]),
      ],
    ];

    final seen = <String>{};
    final all = <Concert>[];
    final log = <String>[];
    String? firstErr;
    var okGroups = 0;
    // Instagram de tus bares (Apify), si hay token y @usuarios.
    final handles = [
      for (final b in bars)
        if (ConcertService.barHandle(b) != null) ConcertService.barHandle(b)!,
    ];
    final apify = AiSettings.instance.apifyKey.trim();
    if (apify.isNotEmpty && handles.isNotEmpty) {
      try {
        final list = await _instagram(apify, handles, from, to);
        all.addAll(list);
        okGroups++;
        log.add('Instagram de bares: $_igStats → ${ConcertService._lastRaw} eventos, '
            '${list.length} vigentes');
      } catch (e) {
        log.add('Instagram de bares: ${_igStats.isEmpty ? '' : '$_igStats → '}error: $e');
      }
    } else if (apify.isEmpty) {
      log.add('Instagram de bares: falta el token de Apify');
    } else {
      log.add('Instagram de bares: escribe el @usuario en Mis bares');
    }
    for (final g in groups) {
      if (g.value.isEmpty) continue;
      final found = <String>[];
      String? searchErr;
      for (final job in g.value) {
        if (job['extract'] is List) {
          found.addAll(await _extract(key, (job['extract'] as List).cast<String>()));
          continue;
        }
        try {
          final r = await http
              .post(
                Uri.parse('https://api.tavily.com/search'),
                headers: {
                  'Authorization': 'Bearer $key',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({'search_depth': 'basic', ...job}),
              )
              .timeout(const Duration(seconds: 30));
          if (r.statusCode != 200) {
            searchErr = r.statusCode == 401 || r.statusCode == 403
                ? 'clave de Tavily rechazada'
                : r.statusCode == 429 || r.statusCode == 432
                    ? 'se acabaron las búsquedas gratis de Tavily'
                    : 'Tavily error ${r.statusCode}';
            if (r.statusCode == 401 || r.statusCode == 403) {
              lastLog.value = searchErr;
              throw searchErr;
            }
            continue;
          }
          final j = jsonDecode(utf8.decode(r.bodyBytes));
          for (final it in (j['results'] as List? ?? const [])) {
            if (it is! Map) continue;
            final url = (it['url'] ?? '').toString();
            if (url.isEmpty || !seen.add(url)) continue;
            var content = (it['content'] ?? '').toString();
            if (content.length > 500) content = content.substring(0, 500);
            found.add('- ${it['title'] ?? ''}\n  URL: $url\n  $content');
          }
        } on String {
          rethrow;
        } catch (err) {
          AppLog.w('concert_service', err);
          searchErr = 'sin conexión';
        }
      }
      // Pausa corta entre grupos para no saturar el plan gratis de la IA.
      if (okGroups > 0 || log.isNotEmpty) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      if (found.isEmpty) {
        log.add('${g.key}: 0 resultados${searchErr == null ? '' : ' ($searchErr)'}');
        continue;
      }
      try {
        final list = await _organize(found.join('\n'), from, to);
        all.addAll(list);
        okGroups++;
        log.add('${g.key}: ${found.length} resultados → ${list.length} conciertos');
      } catch (e) {
        firstErr ??= '$e';
        log.add('${g.key}: ${found.length} resultados → error: $e');
      }
    }
    lastLog.value = log.join('\n');
    if (okGroups == 0) {
      throw firstErr ?? 'Tavily no encontró resultados';
    }
    return ConcertService._upcoming(all);
  }

  /// Lee páginas de agenda con Tavily Extract.
  Future<List<String>> _extract(String key, List<String> urls) async {
    try {
      final r = await http
          .post(
            Uri.parse('https://api.tavily.com/extract'),
            headers: {
              'Authorization': 'Bearer $key',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'urls': urls}),
          )
          .timeout(const Duration(seconds: 45));
      if (r.statusCode != 200) return const [];
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      return [
        for (final it in (j['results'] as List? ?? const []))
          if (it is Map)
            '- Agenda ${it['url']}\n  URL: ${it['url']}\n  ${_cut((it['raw_content'] ?? '').toString(), 6000)}',
      ];
    } catch (err) {
      AppLog.w('concert_service', err);
      return const [];
    }
  }

  static String _cut(String t, int n) => t.length > n ? t.substring(0, n) : t;

  /// Ejecuta un actor de Apify, espera a que termine y devuelve sus datos.
  Future<List<dynamic>> _apifyRun(
      String token, String actor, Map<String, dynamic> input) async {
    // Se lanza la ejecución y se espera a que termine (puede tardar 1-3
    // min); así se sabe si falló y por qué.
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse('https://api.apify.com/v2/acts/$actor/runs'),
            // El token va en la cabecera, no en la URL (no queda en registros).
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(input),
          )
          .timeout(const Duration(seconds: 30));
    } catch (err) {
      AppLog.w('concert_service', err);
      throw 'Apify no respondió';
    }
    if (r.statusCode == 401 || r.statusCode == 403) throw 'token de Apify rechazado';
    if (r.statusCode == 402) throw 'se acabó el crédito gratis de Apify';
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw 'Apify error ${r.statusCode}: ${_cut(utf8.decode(r.bodyBytes), 120)}';
    }
    var run = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['data'] as Map;
    final runId = run['id'];
    var status = (run['status'] ?? '').toString();
    final until = DateTime.now().add(const Duration(minutes: 4));
    while ((status == 'READY' || status == 'RUNNING') &&
        DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(seconds: 8));
      try {
        final st = await http
            .get(Uri.parse('https://api.apify.com/v2/actor-runs/$runId'),
                headers: {'Authorization': 'Bearer $token'})
            .timeout(const Duration(seconds: 20));
        if (st.statusCode == 200) {
          run = (jsonDecode(utf8.decode(st.bodyBytes)) as Map)['data'] as Map;
          status = (run['status'] ?? '').toString();
        }
      } catch (e) { AppLog.w('concert_service', e); }
    }
    final msg = (run['statusMessage'] ?? '').toString();
    if (status == 'RUNNING' || status == 'READY') {
      throw 'Apify sigue trabajando; vuelve a actualizar en unos minutos';
    }
    final dsId = run['defaultDatasetId'];
    try {
      r = await http
          .get(
              Uri.parse('https://api.apify.com/v2/datasets/$dsId/items'
                  '?clean=true&format=json'),
              headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 30));
    } catch (err) {
      AppLog.w('concert_service', err);
      throw 'no se pudieron descargar las publicaciones';
    }
    if (status != 'SUCCEEDED' && r.bodyBytes.length < 5) {
      throw 'Apify terminó con estado $status${msg.isEmpty ? '' : ': ${_cut(msg, 150)}'}';
    }
    final items = jsonDecode(utf8.decode(r.bodyBytes));
    final posts = items is List
        ? items.where((e) => e is Map && e['url'] != null && e['error'] == null).toList()
        : <dynamic>[];
    if (posts.isEmpty) {
      throw 'sin publicaciones ($status${msg.isEmpty ? '' : ': ${_cut(msg, 150)}'})';
    }
    return posts;
  }

  /// Lee las publicaciones recientes de los bares con Apify y le pasa a
  /// Gemini el texto y las imágenes de los flyers.
  Future<List<Concert>> _instagram(
      String token, List<String> handles, String from, String to) async {
    // 1) Lector económico; 2) si Instagram lo bloquea, el lector oficial
    //    de Apify (más caro, pero con conexiones que bloquean menos).
    List<dynamic> items = const [];
    var note = '';
    try {
      items = await _apifyRun(token, 'themineworks~instagram-post-scraper', {
        'usernames': handles,
        'maxPostsPerProfile': 12,
        'newerThan': '45 days',
        'skipPinned': false,
      });
    } catch (e) {
      note = 'económico: $e';
    }
    if (items.isEmpty) {
      try {
        items = await _apifyRun(token, 'apify~instagram-scraper', {
          'directUrls': [for (final h in handles) 'https://www.instagram.com/$h/'],
          'resultsType': 'posts',
          'resultsLimit': 12,
          'onlyPostsNewerThan': '45 days',
          'addParentData': false,
        });
      } catch (e) {
        throw 'Instagram bloqueó la lectura (oficial: $e; $note)';
      }
    }

    _igStats = '';
    final texts = <String>[];
    final images = <Map<String, dynamic>>[];
    var bytes = 0;
    for (final it in items) {
      if (it is! Map) continue;
      final user = (it['ownerUsername'] ?? it['username'] ?? '').toString();
      final when = (it['timestamp'] ?? '').toString();
      final url = (it['url'] ?? '').toString();
      final cap = _cut((it['caption'] ?? '').toString(), 700);
      texts.add('- [${images.length < 14 ? 'IMAGEN ${images.length + 1}' : 'sin imagen'}] '
          '@$user publicado $when\n  URL: $url\n  $cap');
      final img = (it['displayUrl'] ?? '').toString();
      if (img.isEmpty || images.length >= 14 || bytes > 5000000) continue;
      try {
        final ir = await http.get(Uri.parse(img)).timeout(const Duration(seconds: 15));
        if (ir.statusCode == 200 && ir.bodyBytes.length < 1500000) {
          bytes += ir.bodyBytes.length;
          images.add({
            'inline_data': {
              'mime_type': ir.headers['content-type']?.split(';').first ?? 'image/jpeg',
              'data': base64Encode(ir.bodyBytes),
            }
          });
        }
      } catch (e) { AppLog.w('concert_service', e); }
    }
    final users = <String>{
      for (final it in items)
        if (it is Map) (it['ownerUsername'] ?? it['username'] ?? '').toString()
    }..remove('');
    final missing = handles.where((h) => !users.contains(h)).toList();
    _igStats = '${items.length} publicaciones de ${users.length} perfiles, '
        '${images.length} flyers leídos'
        '${missing.isEmpty ? '' : '; sin publicaciones: @${missing.join(', @')}'}';
    final prompt =
        'Estas son publicaciones recientes de Instagram de bares ${GenreProfile.current.barsKind} de '
        'Medellín, con sus flyers como imágenes (IMAGEN 1, 2… en el mismo '
        'orden). Hoy es $from. Extrae SOLO los toques, conciertos o eventos de '
        'música en vivo anunciados entre $from y $to: lee la fecha, la hora, '
        'las bandas y el cover en el texto o en la imagen del flyer. Si el '
        'flyer no dice el año, asume el próximo que corresponda a esa fecha; '
        'si solo dice el día de la semana ("este sábado"), calcúlalo a partir '
        'de la fecha de publicación. '
        'Ignora promociones de comida o tragos sin música en vivo. En '
        '"ciudad" pon Medellín, en "lugar" el nombre del bar, en "tipo" pon '
        '"bar", en "fuente" la '
        'URL de la publicación y en "hora" la hora y el cover si aparecen. '
        'Si no hay ninguno, responde {"conciertos":[]}. Responde solo con '
        'JSON: {"conciertos":[{"banda":"","ciudad":"","lugar":"",'
        '"fecha":"AAAA-MM-DD o vacío","cuando":"","hora":"","boletas":"",'
        '"fuente":"","genero":"","tipo":"bar|escenario|festival"}]}\n\nPublicaciones:\n${texts.join('\n')}';
    final s = AiSettings.instance;
    final gKey = s.geminiKey.trim();
    final errs = <String>[];
    if (gKey.isNotEmpty) {
      for (final model in <String>{s.geminiModel, 'gemini-flash-lite-latest'}) {
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            return ConcertService._parse(await _gemini(model, gKey, prompt,
                search: false, extraParts: images));
          } catch (e) {
            if ('$e'.contains('503') && attempt < 2) {
              await Future<void>.delayed(Duration(seconds: 4 * (attempt + 1)));
              continue;
            }
            errs.add('Gemini: $e');
            break;
          }
        }
      }
    }
    // Sin Gemini: Groq solo con el texto de las publicaciones.
    final qKey = s.groqKey.trim();
    if (qKey.isNotEmpty) {
      try {
        return ConcertService._parse(await _groq(s.groqModel, qKey, _cut(prompt, 14000), json: true));
      } catch (e) {
        errs.add('Groq: $e');
      }
    }
    throw errs.isEmpty ? 'falta clave de Gemini' : errs.join('; ');
  }

  /// Pide a Gemini (o Groq) que convierta resultados de búsqueda en la lista.
  Future<List<Concert>> _organize(String results, String from, String to) async {
    final system =
        'Extrae conciertos ${GenreProfile.current.ofMusic} de estos resultados de búsqueda. Hoy es '
        '$from. Usa SOLO la información de los resultados, no inventes nada. '
        'Si no sabes qué banda o artista toca, deja "banda" vacía: nunca '
        'pongas el nombre del lugar como banda. '
        'Incluye conciertos, festivales y toques en bares ${ConcertService._scope}, que se hagan '
        'en Colombia entre $from y $to. Fíjate bien en el AÑO: los resultados '
        'pueden traer noticias viejas de la misma banda; descarta solo lo que '
        'ya pasó y conserva el anuncio nuevo. Si un evento está anunciado sin '
        'fecha exacta, deja "fecha" vacía y pon en "cuando" lo que se sepa. '
        'En "fuente" pon la URL del resultado. Si la URL es de una boletería '
        'o de Eventbrite, ponla también en "boletas". Para festivales usa como '
        '"banda" el nombre del festival y entre paréntesis las bandas '
        'principales. En "lugar" pon el escenario o el nombre del bar. En '
        '"tipo" pon "bar" si es en un bar, pub, club o café; "festival" si es '
        'un festival; si no, "escenario". Si no '
        'hay ningún concierto, responde {"conciertos":[]}. Responde solo con '
        'JSON: {"conciertos":[{"banda":"","ciudad":"","lugar":"",'
        '"fecha":"AAAA-MM-DD o vacío","cuando":"","hora":"","boletas":"",'
        '"fuente":"","genero":"${ConcertService._genreList}","tipo":"bar|escenario|festival"}]}';
    final errs = <String>[];
    final s = AiSettings.instance;
    final gKey = s.geminiKey.trim();
    if (gKey.isNotEmpty) {
      for (final model in <String>{
        s.geminiModel,
        'gemini-flash-lite-latest',
        'gemini-2.5-flash',
      }) {
        // 503 = servidores saturados: espera y reintenta hasta 2 veces.
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            return ConcertService._parse(await _gemini(
                model, gKey, '$system\n\nResultados de búsqueda:\n$results',
                search: false));
          } catch (e) {
            final busy = '$e'.contains('503') || '$e'.contains('límite');
            if (busy && attempt < 2) {
              await Future<void>.delayed(Duration(seconds: 4 * (attempt + 1)));
              continue;
            }
            errs.add('Gemini ($model): $e');
            break;
          }
        }
      }
    }
    final qKey = s.groqKey.trim();
    if (qKey.isNotEmpty) {
      final short =
          results.length > 14000 ? results.substring(0, 14000) : results;
      for (final model in <String>{s.groqModel, 'openai/gpt-oss-20b'}) {
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            // Segundo intento sin modo JSON estricto (Groq lo rechaza si
            // el modelo se desvía un poco).
            return ConcertService._parse(await _groq(
                model, qKey, '$system\n\nResultados de búsqueda:\n$short',
                json: attempt == 0));
          } catch (e) {
            if ('$e'.contains('límite') && attempt == 0) {
              await Future<void>.delayed(const Duration(seconds: 8));
            }
            if (attempt == 1) errs.add('Groq ($model): $e');
          }
        }
      }
    }
    throw errs.isEmpty ? 'falta clave de Gemini o Groq' : errs.join('; ');
  }

  static String _why(int code) {
    if (code == 429) return 'límite alcanzado o búsqueda no incluida en el plan gratis';
    if (code == 401 || code == 403) return 'clave rechazada';
    if (code == 404) return 'modelo no disponible';
    if (code == 400) return 'solicitud rechazada (400)';
    return 'error $code';
  }

  Future<String> _gemini(String model, String key, String prompt,
      {bool search = true,
      List<Map<String, dynamic>> extraParts = const []}) async {
    // Como AiClient: se revisa el cupo antes y solo se descuenta si hubo
    // respuesta. Antes cada reintento fallido gastaba un uso.
    if (!await AiBudget.has(AiFeature.conciertos)) {
      throw 'tope diario de IA para conciertos alcanzado';
    }
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/'
                '$model:generateContent'),
            headers: {'x-goog-api-key': key, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                    ...extraParts,
                  ],
                }
              ],
              if (search)
                'tools': [
                  {'google_search': {}}
                ],
              'generationConfig': {
                'temperature': 0.2,
                'maxOutputTokens': 16000,
                if (!search) 'responseMimeType': 'application/json',
                if (!search)
                  'thinkingConfig': model.contains('2.5')
                      ? {'thinkingBudget': 0}
                      : {'thinkingLevel': 'low'},
              },
            }),
          )
          .timeout(const Duration(seconds: 90));
    } catch (err) {
      AppLog.w('concert_service', err);
      throw 'sin conexión o tardó demasiado';
    }
    if (r.statusCode != 200) throw _why(r.statusCode);
    String reason = '';
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final c = j['candidates'][0];
      reason = (c['finishReason'] ?? '').toString();
      final parts = c['content']['parts'] as List;
      final t = parts
          .where((p) => p is Map && p['thought'] != true)
          .map((p) => (p as Map)['text'] ?? '')
          .join('\n');
      if (t.trim().isNotEmpty) {
        unawaited(AiBudget.take(AiFeature.conciertos));
        return t;
      }
    } catch (e) { AppLog.w('concert_service', e); }
    throw reason.isEmpty || reason == 'STOP'
        ? 'respuesta vacía'
        : 'respuesta cortada ($reason)';
  }

  /// Groq Compound busca en la web por su cuenta.
  Future<String> _groq(String model, String key, String prompt,
      {bool json = false}) async {
    // Como AiClient: se revisa el cupo antes y solo se descuenta si hubo
    // respuesta. Antes cada reintento fallido gastaba un uso.
    if (!await AiBudget.has(AiFeature.conciertos)) {
      throw 'tope diario de IA para conciertos alcanzado';
    }
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
            headers: {
              'Authorization': 'Bearer $key',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'temperature': 0.2,
              if (json) 'response_format': {'type': 'json_object'},
              if (model.startsWith('openai/gpt-oss')) 'reasoning_effort': 'low',
              'messages': [
                {'role': 'user', 'content': prompt}
              ],
            }),
          )
          .timeout(const Duration(seconds: 90));
    } catch (err) {
      AppLog.w('concert_service', err);
      throw 'sin conexión o tardó demasiado';
    }
    if (r.statusCode != 200) throw _why(r.statusCode);
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final t = j['choices'][0]['message']['content'];
      if (t is String && t.trim().isNotEmpty) {
        unawaited(AiBudget.take(AiFeature.conciertos));
        return t;
      }
    } catch (e) { AppLog.w('concert_service', e); }
    throw 'respuesta vacía';
  }
}
