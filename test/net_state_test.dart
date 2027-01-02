import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/net_state.dart';

void main() {
  test('errores de red se reconocen', () {
    expect(NetState.isNetError(const SocketException('x')), isTrue);
    expect(NetState.isNetError(TimeoutException('x')), isTrue);
    expect(NetState.isNetError(Exception('Failed host lookup: youtube')), isTrue);
  });

  test('un error que no es de red no se confunde', () {
    expect(NetState.isNetError(const FormatException('json')), isFalse);
    expect(NetState.isNetError(StateError('x')), isFalse);
  });

  test('set solo avisa cuando cambia', () {
    var n = 0;
    void l() => n++;
    NetState.online.addListener(l);
    NetState.set(true);
    NetState.set(false);
    NetState.set(false);
    NetState.set(true);
    NetState.online.removeListener(l);
    expect(n, 2);
  });
}
