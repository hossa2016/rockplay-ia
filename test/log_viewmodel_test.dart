import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/log/log_viewmodel.dart';

class _FakeLog implements LogRepository {
  List<String> data;
  String? shared;
  _FakeLog(this.data);

  @override
  List<String> lines() => data;
  @override
  Future<void> clear() async => data = [];
  @override
  Future<LogDevice> device() async => LogDevice(
      app: 'RockPlay IA 2.0.0 (compilación 300)',
      os: 'android 15',
      mode: 'Rock',
      now: DateTime(2026, 12, 20, 0, 45));
  @override
  Future<void> share(String text) async => shared = text;
  final ValueNotifier<bool> diag = ValueNotifier(false);
  @override
  ValueListenable<bool> get cutDiag => diag;
  @override
  Future<void> setCutDiag(bool on) async {
    diag.value = on;
    data = [...data, 'diag $on'];
  }

  int synced = 0;
  @override
  Future<void> sync() async => synced++;
}

void main() {
  const e1 = '00:01 E [player] falló', w1 = '00:02 W [red] sin conexión';
  const i1 = '00:03 I [embed] listo', e2 = '00:04 E [ia] sin clave';
  late _FakeLog fake;
  late ProviderContainer c;
  LogViewModel vm() => c.read(logViewModelProvider.notifier);
  LogState st() => c.read(logViewModelProvider);

  setUp(() {
    fake = _FakeLog([e1, w1, i1, e2]);
    c = ProviderContainer(
        overrides: [logRepositoryProvider.overrideWithValue(fake)]);
    c.listen(logViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('el reporte manda lo más reciente primero y como máximo 150 líneas', () {
    final lines = [for (var i = 1; i <= 400; i++) 'línea $i'];
    final r = LogLogic.forReport(lines);
    expect(r.length, 150);
    expect(r.first, 'línea 400');
    expect(r.last, 'línea 251');
    expect(LogLogic.forReport(['a', 'b']), ['b', 'a']);
  });

  test('cuenta errores y avisos, y muestra lo más reciente arriba', () {
    expect(st().errors, 2);
    expect(st().warnings, 1);
    expect(st().shown, [e2, i1, w1, e1]);
  });

  test('«Solo errores» filtra', () {
    vm().setOnlyErrors(true);
    expect(st().shown, [e2, e1]);
    vm().setOnlyErrors(false);
    expect(st().shown.length, 4);
  });

  test('borrar deja la lista vacía', () async {
    await vm().clear();
    expect(st().lines, isEmpty);
    expect(st().shown, isEmpty);
  });

  test('enviar comparte encabezado y líneas, lo último primero', () async {
    await vm().send();
    expect(
        fake.shared,
        'Reporte de RockPlay IA 2.0.0 (compilación 300)\n'
        'Teléfono: android 15\n'
        'Modo: Rock\n'
        'Fecha: 2026-12-20 00:45\n'
        '----\n'
        '(lo más reciente primero)\n'
        '$e2\n$i1\n$w1\n$e1');
  });

  test('diagnóstico del corte: se enciende y el envío trae lo último', () async {
    await vm().setCutDiag(true);
    expect(fake.diag.value, isTrue);
    expect(st().lines.last, 'diag true');
    fake.data = [...fake.data, 'nueva línea'];
    await vm().send();
    expect(fake.synced, 1);
    expect(fake.shared, contains('nueva línea'));
  });

  test('informe de reproducción: solo lo de la música y los datos del teléfono', () {
    final lines = [
      '2027-01-01 10:00:00 I [audio] Pausa: la pidió Android',
      '2027-01-01 10:00:01 I [asistente] lista lista',
      '2027-01-01 10:00:02 E [asistente] clave rechazada',
      '2027-01-01 10:00:03 W [embed] error 150',
      '2027-01-01 10:00:04 I [salto] «One» a los 5 s',
    ];
    expect(LogLogic.isPlayback(lines[0]), isTrue);
    expect(LogLogic.isPlayback(lines[1]), isFalse);
    final d = LogDevice(
        app: 'RockPlay', os: 'android 15', mode: 'Rock',
        now: DateTime(2027), extra: 'WebView: 131');
    final r = LogLogic.playbackReport(d, lines);
    expect(r, contains('WebView: 131'));
    final play = r.split('== Otros errores ==').first;
    expect(play, contains('Pausa: la pidió Android'));
    expect(play, contains('error 150'));
    expect(play, isNot(contains('lista lista')));
    expect(r.split('== Otros errores ==').last, contains('clave rechazada'));
  });
}
