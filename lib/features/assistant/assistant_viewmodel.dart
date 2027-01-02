import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/assistant_repository.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';

export '../../data/repositories/assistant_repository.dart'
    show AssistantRepository, AssistantResult, ChatMsg, AiLimit, AiFailure;

/// Foto de la pantalla del Asistente.
class AssistantState {
  final List<ChatMsg> msgs;
  final bool busy;
  final bool expanding;
  final bool noKeys;

  /// Listas repetidas del día (salieron de la lista guardada del ánimo):
  /// muestran «Otra lista». Clave: la lista; valor: el ánimo.
  final Map<AssistantResult, String> reused;

  /// Sube cada vez que llegan portadas, para repintar.
  final int covers;

  const AssistantState({
    this.msgs = const [],
    this.busy = false,
    this.expanding = false,
    this.noKeys = false,
    this.reused = const {},
    this.covers = 0,
  });

  AssistantState copyWith({
    List<ChatMsg>? msgs,
    bool? busy,
    bool? expanding,
    bool? noKeys,
    Map<AssistantResult, String>? reused,
    int? covers,
  }) =>
      AssistantState(
        msgs: msgs ?? this.msgs,
        busy: busy ?? this.busy,
        expanding: expanding ?? this.expanding,
        noKeys: noKeys ?? this.noKeys,
        reused: reused ?? this.reused,
        covers: covers ?? this.covers,
      );
}

/// Lo que devuelve [AssistantViewModel.send]: la lista nueva y si salió de
/// la guardada del día (sin IA).
typedef SendResult = ({AssistantResult result, bool cached});

/// Lo que hace falta para deshacer «Descartar lista».
typedef Closed = ({ChatMsg msg, ChatMsg? question, int at});

/// ViewModel del Asistente: la conversación, las peticiones a la IA, las
/// portadas y lo que se guarda.
class AssistantViewModel extends Notifier<AssistantState> {
  AssistantRepository get _repo => ref.read(assistantRepositoryProvider);

  /// Turno de la petición en curso: «Detener» lo cambia y la respuesta que
  /// llegue tarde se descarta.
  int _turn = 0;
  final Set<AssistantResult> _covering = {};

  /// Espera de los reintentos y de las portadas (las pruebas la acortan).
  Duration retryDelay = const Duration(seconds: 60);
  Duration coverGap = const Duration(milliseconds: 150);

  @override
  AssistantState build() {
    unawaited(Future<void>.microtask(_start));
    return const AssistantState();
  }

  Future<void> _start() async {
    final l = await _repo.loadChat();
    if (!ref.mounted) return;
    if (l.isNotEmpty && state.msgs.isEmpty) {
      state = state.copyWith(msgs: l);
      // Al volver, completar las portadas que faltaran en la última lista.
      for (final m in l.reversed) {
        if (m.result != null) {
          unawaited(loadCovers(m.result!));
          break;
        }
      }
    }
    await refreshKeys();
  }

  Future<void> refreshKeys() async {
    await _repo.loadAiSettings();
    if (ref.mounted) state = state.copyWith(noKeys: _repo.noKeys);
  }

  // Textos y datos que la pantalla muestra.
  AssistantRepository get repo => _repo;
  int get maxSongs => _repo.maxSongs;
  bool get fromFriend => _repo.fromFriend;
  bool get generalMode => _repo.generalMode;
  String get guideName => _repo.guideName;
  List<String> get tweaks => [
        'Más tranquilo',
        _repo.byMode('Más pesado', 'Más movido'),
        'Solo en español',
        'Más canciones nuevas',
      ];
  AiLimit limitIn(String? note) => AiFailure.limitIn(note);

  void _set(List<ChatMsg> msgs) {
    state = state.copyWith(msgs: msgs);
    _persist();
  }

  void _persist() => unawaited(_repo.saveChat(state.msgs));

  /// Detiene la petición en curso. Devuelve false si no había ninguna.
  bool stop() {
    if (!state.busy) return false;
    _turn++;
    state = state.copyWith(busy: false, msgs: [
      ...state.msgs,
      ChatMsg(false, 'Listo, lo detuve. Pídeme otra cosa cuando quieras.'),
    ]);
    _persist();
    return true;
  }

  /// Resumen de la respuesta anterior para que la IA tenga contexto.
  static String summary(ChatMsg m) {
    final r = m.result;
    if (r == null || r.songs.isEmpty) return m.text;
    final names = r.songs.take(10).map((s) => '${s.artist} - ${s.title}');
    return '${m.text} Lista "${r.title}": ${names.join('; ')}';
  }

  /// Pide una lista. null si no había texto, ya había otra petición, se
  /// detuvo o se salió de la pantalla.
  Future<SendResult?> send(String text, {bool fresh = false}) async {
    final t = text.trim();
    if (t.isEmpty || state.busy) return null;
    // Mismo ánimo el mismo día: la lista de antes, al instante y sin IA.
    if (!fresh) {
      final cached = await _repo.moodToday(t);
      if (!ref.mounted || state.busy) return null;
      if (cached != null) {
        state = state.copyWith(
          msgs: [
            ...state.msgs,
            ChatMsg(true, t),
            ChatMsg(false, cached.reply, cached),
          ],
          reused: {...state.reused, cached: t},
        );
        _persist();
        unawaited(loadCovers(cached));
        return (result: cached, cached: true);
      }
    }
    final history = [
      for (final m in state.msgs)
        AiMessage(m.fromUser, m.fromUser ? m.text : summary(m)),
    ];
    state = state.copyWith(busy: true, msgs: [...state.msgs, ChatMsg(true, t)]);
    final turn = ++_turn;
    AssistantResult r;
    try {
      r = await _repo.ask(t, history);
    } catch (_) {
      r = const AssistantResult(
          'No pude armar la lista ahora. Revisa tu conexión e inténtalo de nuevo.',
          '',
          <Song>[],
          'Reglas simples');
    }
    if (!ref.mounted || turn != _turn) return null;
    state = state.copyWith(
        busy: false, msgs: [...state.msgs, ChatMsg(false, r.reply, r)]);
    _persist();
    unawaited(loadCovers(r));
    unawaited(_repo.keepMood(t, r));
    _retryLater(t, history, r);
    return (result: r, cached: false);
  }

  /// Si la IA trajo bastante menos del máximo, conviene pedir un lote más.
  bool wantsMore(AssistantResult r) {
    final mx = _repo.maxSongs;
    return (r.source == 'Gemini' || r.source == 'Groq') &&
        r.songs.length >= 3 &&
        mx >= 60 &&
        r.songs.length < mx * 0.8;
  }

  /// Si la lista salió con reglas por un límite POR MINUTO de la IA, se
  /// vuelve a pedir sola una vez y, si ahora responde la IA, la lista con
  /// reglas se reemplaza por la nueva. No pasa si mientras tanto se pidió
  /// otra cosa o se salió de la pantalla.
  void _retryLater(String text, List<AiMessage> history, AssistantResult r) {
    if (r.source != 'Reglas simples' || !AiFailure.retryable(r.note)) {
      return;
    }
    final turn = _turn;
    Future<void>.delayed(retryDelay, () async {
      if (!ref.mounted || turn != _turn || state.busy) return;
      if (!state.msgs.any((m) => identical(m.result, r))) return;
      AssistantResult again;
      try {
        again = await _repo.ask(text, history);
      } catch (e) {
        AppLog.w('asistente', e);
        return;
      }
      if (!ref.mounted || turn != _turn || again.source == 'Reglas simples') {
        return;
      }
      final j = state.msgs.indexWhere((m) => identical(m.result, r));
      if (j < 0) return;
      _set([...state.msgs]..[j] = ChatMsg(false, again.reply, again));
      unawaited(_repo.keepMood(text, again));
      unawaited(loadCovers(again));
    });
  }

  /// «Reintentar con IA» en una lista hecha con reglas: vuelve a pedirla y,
  /// si ahora responde la IA, la reemplaza en su sitio. false si la IA
  /// sigue sin responder (la lista con reglas se queda).
  Future<bool> retryWithAi(ChatMsg m) async {
    if (state.busy) return false;
    final i = state.msgs.indexOf(m);
    if (i < 1 || !state.msgs[i - 1].fromUser) return false;
    final q = state.msgs[i - 1].text;
    final history = [
      for (final x in state.msgs.take(i - 1))
        AiMessage(x.fromUser, x.fromUser ? x.text : summary(x)),
    ];
    state = state.copyWith(busy: true);
    final turn = ++_turn;
    AssistantResult r;
    try {
      r = await _repo.ask(q, history);
    } catch (e) {
      AppLog.w('asistente', e);
      if (ref.mounted && turn == _turn) state = state.copyWith(busy: false);
      return false;
    }
    if (!ref.mounted || turn != _turn) return false;
    state = state.copyWith(busy: false);
    if (r.source == 'Reglas simples') return false;
    final j = state.msgs.indexWhere((x) => identical(x, m));
    if (j < 0) return false;
    _set([...state.msgs]..[j] = ChatMsg(false, r.reply, r));
    unawaited(_repo.keepMood(q, r));
    unawaited(loadCovers(r));
    return true;
  }

  /// Busca las portadas reales de toda la lista, una por una (Deezer limita
  /// el ritmo de peticiones).
  Future<void> loadCovers(AssistantResult r) async {
    if (!_covering.add(r)) return;
    try {
      for (var i = 0; i < r.songs.length; i++) {
        if (!ref.mounted) return;
        final s = r.songs[i];
        if (s.image.isNotEmpty) continue;
        try {
          final c = await _repo.coverFor(s.artist, s.title);
          if (c.isNotEmpty) {
            r.songs[i] = Song(
              title: s.title,
              artist: s.artist,
              album: s.album,
              image: c,
              url: s.url,
              videoId: s.videoId,
              query: s.query,
            );
            if (ref.mounted && (i < 8 || i % 5 == 0)) {
              state = state.copyWith(covers: state.covers + 1);
            }
          }
        } catch (e) {
          AppLog.w('asistente', e);
        }
        await Future<void>.delayed(coverGap);
      }
      if (!ref.mounted) return;
      state = state.copyWith(covers: state.covers + 1);
      // Las portadas también quedan guardadas en la conversación.
      _persist();
    } finally {
      _covering.remove(r);
    }
  }

  /// Agrega canciones a la lista hasta el máximo. Devuelve cuántas agregó
  /// (null si no se pudo o no había espacio).
  Future<int?> expand(AssistantResult cur) async {
    if (state.busy) return null;
    final mx = _repo.maxSongs;
    final room = mx - cur.songs.length;
    if (room <= 0) return null;
    state = state.copyWith(busy: true, expanding: true);
    try {
      final r = await _repo.ask(
          'Amplía la lista "${cur.title}" con ${room > 40 ? 40 : room} canciones más, distintas a las '
              'que ya tienes: ${cur.songs.take(40).map((s) => '${s.artist} - ${s.title}').join('; ')}',
          const <AiMessage>[]);
      // Comparación sin mayúsculas, paréntesis ni «remaster»: antes
      // «Song» y «Song (Remastered)» entraban las dos.
      String k(Song s) => '${s.artist}|${s.title}'
          .toLowerCase()
          .replaceAll(RegExp(r'\(.*?\)|\[.*?\]|\s-\s.*$'), '')
          .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ|]'), '');
      final seen = {for (final s in cur.songs) k(s)};
      var added = 0;
      for (final s in r.songs) {
        if (cur.songs.length >= mx) break;
        if (seen.add(k(s))) {
          cur.songs.add(s);
          added++;
        }
      }
      if (!ref.mounted) return null;
      state = state.copyWith(busy: false, expanding: false);
      // Lo que agrega «Ampliar» también se guarda.
      _persist();
      unawaited(loadCovers(cur));
      return added;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(busy: false, expanding: false);
      return null;
    }
  }

  /// Guarda la lista en Mi música; devuelve el nombre con que quedó.
  Future<String> save(AssistantResult r) => _repo.savePlaylist(r);

  /// Quita una lista (y la pregunta que la pidió). null si ya no estaba.
  Closed? close(ChatMsg m) {
    final i = state.msgs.indexOf(m);
    if (i < 0) return null;
    final l = [...state.msgs]..removeAt(i);
    ChatMsg? q;
    if (i - 1 >= 0 && l[i - 1].fromUser) q = l.removeAt(i - 1);
    _set(l);
    return (msg: m, question: q, at: q != null ? i - 1 : i);
  }

  void undoClose(Closed c) {
    if (!ref.mounted) return;
    final l = [...state.msgs];
    final pos = c.at.clamp(0, l.length);
    l.insertAll(pos, [if (c.question != null) c.question!, c.msg]);
    _set(l);
  }

  /// Borra la conversación y devuelve la anterior (para deshacer).
  List<ChatMsg> clear() {
    final old = state.msgs;
    _set(const []);
    return old;
  }

  void restore(List<ChatMsg> old) {
    if (ref.mounted) _set([...old]);
  }
}

final assistantViewModelProvider =
    NotifierProvider.autoDispose<AssistantViewModel, AssistantState>(
        AssistantViewModel.new);
