import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/assistant_repository.dart';
import 'package:rockplay/features/assistant/assistant_viewmodel.dart';
import 'package:rockplay/models/song.dart';

Song _s(String a, String t) =>
    Song(title: t, artist: a, album: '', image: '', url: '', videoId: '', query: '');

/// Repositorio falso: solo lo que usa el ViewModel.
class _FakeAssistant extends Fake implements AssistantRepository {
  List<ChatMsg> saved = [];
  List<ChatMsg> stored = [];
  final Map<String, AssistantResult> moods = {};
  final List<String> asked = [];
  final List<AssistantResult> answers = [];
  int max = 40;
  Completer<void>? gate;

  @override
  Future<AssistantResult> ask(String text, List<AiMessage> history) async {
    asked.add(text);
    if (gate != null) await gate!.future;
    return answers.removeAt(0);
  }

  @override
  Future<List<ChatMsg>> loadChat() async => stored;
  @override
  Future<void> saveChat(List<ChatMsg> msgs) async => saved = [...msgs];
  @override
  Future<AssistantResult?> moodToday(String mood) async => moods[mood];
  @override
  Future<void> keepMood(String mood, AssistantResult r) async =>
      moods[mood] = r;
  @override
  Future<String> coverFor(String artist, String title) async => 'img:$title';
  @override
  Future<void> loadAiSettings() async {}
  @override
  bool get noKeys => true;
  @override
  int get maxSongs => max;
  @override
  String byMode(String rock, String general) => rock;
}

void main() {
  late _FakeAssistant fake;
  late ProviderContainer c;
  AssistantViewModel vm() {
    final n = c.read(assistantViewModelProvider.notifier);
    n.coverGap = Duration.zero;
    n.retryDelay = Duration.zero;
    return n;
  }

  AssistantState st() => c.read(assistantViewModelProvider);

  setUp(() {
    fake = _FakeAssistant();
    c = ProviderContainer(
        overrides: [assistantRepositoryProvider.overrideWithValue(fake)]);
    c.listen(assistantViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('carga la conversación guardada y sabe si faltan claves', () async {
    fake.stored = [ChatMsg(true, 'hola')];
    c.dispose();
    c = ProviderContainer(
        overrides: [assistantRepositoryProvider.overrideWithValue(fake)]);
    c.listen(assistantViewModelProvider, (_, __) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(st().msgs.single.text, 'hola');
    expect(st().noKeys, isTrue);
  });

  test('pedir una lista agrega pregunta y respuesta y las guarda', () async {
    fake.answers.add(AssistantResult('Aquí va', 'Rock', [_s('A', 'x')], 'Groq'));
    final r = await vm().send('  Con energía ');
    expect(r!.cached, isFalse);
    expect(fake.asked, ['Con energía']);
    expect(st().msgs.map((m) => m.fromUser), [true, false]);
    expect(st().busy, isFalse);
    expect(fake.saved.length, 2);
    // La lista del ánimo queda guardada para hoy.
    expect(fake.moods['Con energía'], same(r.result));
  });

  test('el mismo ánimo el mismo día no vuelve a preguntar', () async {
    final cached = AssistantResult('De antes', 'Rock', [_s('A', 'x')], 'Groq');
    fake.moods['Melancólico'] = cached;
    final r = await vm().send('Melancólico');
    expect(r!.cached, isTrue);
    expect(fake.asked, isEmpty);
    expect(st().reused[cached], 'Melancólico');
    // «Otra lista» pide una nueva aunque haya guardada.
    fake.answers.add(AssistantResult('Nueva', 'Rock', [_s('B', 'y')], 'Groq'));
    await vm().send('Melancólico', fresh: true);
    expect(fake.asked, ['Melancólico']);
  });

  test('detener descarta la respuesta que llega tarde', () async {
    fake.answers.add(AssistantResult('Tarde', '', [], 'Groq'));
    fake.gate = Completer<void>();
    final f = vm().send('algo');
    await Future<void>.delayed(Duration.zero);
    expect(st().busy, isTrue);
    expect(vm().stop(), isTrue);
    fake.gate!.complete();
    expect(await f, isNull);
    expect(st().msgs.last.text, startsWith('Listo, lo detuve'));
    expect(st().busy, isFalse);
  });

  test('ampliar agrega solo canciones nuevas hasta el máximo', () async {
    fake.max = 3;
    final cur = AssistantResult('', 'Mix', [_s('A', 'x')], 'Groq');
    fake.answers.add(AssistantResult(
        '', '', [_s('a', 'X'), _s('B', 'y'), _s('C', 'z'), _s('D', 'w')], 'Groq'));
    final added = await vm().expand(cur);
    expect(added, 2);
    expect(cur.songs.map((s) => s.title), ['x', 'y', 'z']);
    expect(st().busy, isFalse);
  });

  test('descartar y deshacer devuelven la lista a su sitio', () async {
    fake.answers.add(AssistantResult('R', 'T', [_s('A', 'x')], 'Groq'));
    await vm().send('una');
    final m = st().msgs.last;
    final closed = vm().close(m)!;
    expect(st().msgs, isEmpty);
    vm().undoClose(closed);
    expect(st().msgs.map((x) => x.text), ['una', 'R']);
  });

  test('las portadas se completan y la lista se repinta', () async {
    final r = AssistantResult('', '', [_s('A', 'x'), _s('B', 'y')], 'Groq');
    await vm().loadCovers(r);
    expect(r.songs.map((s) => s.image), ['img:x', 'img:y']);
    expect(st().covers, greaterThan(0));
  });

  test('límite por minuto: reintenta y reemplaza la lista con reglas', () async {
    fake.answers.add(AssistantResult(
        'Con reglas', '', [_s('A', 'x')], 'Reglas simples', AiFailure.perMinute));
    fake.answers.add(AssistantResult('Con IA', '', [_s('B', 'y')], 'Groq'));
    await vm().send('pedido');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(st().msgs.last.text, 'Con IA');
    expect(fake.asked, ['pedido', 'pedido']);
  });

  test('pide más solo si la IA trajo bastante menos del máximo', () {
    fake.max = 100;
    final few = AssistantResult('', '', List.generate(40, (i) => _s('A', '$i')), 'Gemini');
    final rules = AssistantResult('', '', List.generate(40, (i) => _s('A', '$i')), 'Reglas simples');
    expect(vm().wantsMore(few), isTrue);
    expect(vm().wantsMore(rules), isFalse);
  });

  test('si la IA tardó demasiado, reintenta sola una vez', () async {
    fake.answers.add(AssistantResult('Con reglas', '', [_s('A', 'x')],
        'Reglas simples', 'Groq: sin conexión o tardó demasiado'));
    fake.answers.add(AssistantResult('Con IA', '', [_s('B', 'y')], 'Gemini'));
    await vm().send('otro');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(st().msgs.last.text, 'Con IA');
  });

  test('«Reintentar con IA» reemplaza la lista si ahora responde', () async {
    fake.answers.add(AssistantResult(
        'Con reglas', '', [_s('A', 'x')], 'Reglas simples', null));
    await vm().send('Melancólico');
    final m = st().msgs.last;
    fake.answers.add(AssistantResult('Sigue sin IA', '', [], 'Reglas simples'));
    expect(await vm().retryWithAi(m), isFalse);
    expect(st().msgs.last, same(m));
    fake.answers.add(AssistantResult('Con IA', '', [_s('B', 'y')], 'Groq'));
    expect(await vm().retryWithAi(m), isTrue);
    expect(st().msgs.map((x) => x.text), ['Melancólico', 'Con IA']);
    expect(fake.asked, ['Melancólico', 'Melancólico', 'Melancólico']);
  });
}
