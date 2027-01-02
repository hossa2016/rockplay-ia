import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/player/queue_manager.dart';
import 'package:rockplay/services/player/sleep_timer.dart';
import 'package:rockplay/services/player/stall_watchdog.dart';
import 'package:rockplay/services/player/volume_mixer.dart';
import 'package:rockplay/services/player/watchdog_switch.dart';

Song s(String t) => Song(title: t, artist: 'A');

QueueManager q(int n, int at) => QueueManager()
  ..songs = [for (var i = 0; i < n; i++) s('$i')]
  ..index = at;

List<String> titles(QueueManager m) => [for (final x in m.songs) x.title];

void main() {
  group('QueueManager', () {
    test('siguiente según repetir', () {
      expect(q(3, 0).nextIndex(0), 1);
      expect(q(3, 2).nextIndex(0), isNull);
      expect(q(3, 2).nextIndex(1), 0);
      expect(q(3, 1).nextIndex(2), 1);
      expect(q(3, 1).nextIndex(2, manual: true), 2);
      expect(QueueManager().nextIndex(1), isNull);
    });

    test('quitar no toca la actual y corrige el índice', () {
      final m = q(4, 2);
      expect(m.remove(2), isFalse);
      expect(m.remove(0), isTrue);
      expect(m.index, 1);
      expect(m.current!.title, '2');
      expect(m.remove(9), isFalse);
    });

    test('mover sigue a la canción que suena', () {
      final m = q(4, 1);
      m.move(1, 4); // la actual al final
      expect(titles(m), ['0', '2', '3', '1']);
      expect(m.index, 3);
      final n = q(4, 2);
      n.move(0, 4); // una anterior pasa detrás
      expect(n.current!.title, '2');
      expect(n.index, 1);
      final o = q(4, 1);
      o.move(3, 0); // una posterior pasa delante
      expect(o.current!.title, '1');
      expect(o.index, 2);
      expect(q(3, 0).move(1, 2), isFalse); // mismo lugar
    });

    test('barajar solo lo que sigue y deshacer', () {
      final m = q(30, 4);
      final before = titles(m);
      expect(m.shuffleRest(), isTrue);
      expect(titles(m).take(5), before.take(5));
      expect(titles(m).toSet(), before.toSet());
      expect(m.unshuffle(), isTrue);
      expect(titles(m), before);
      expect(m.unshuffle(), isFalse);
      expect(q(3, 2).shuffleRest(), isFalse);
    });

    test('deshacer no aplica si la cola cambió de tamaño', () {
      final m = q(10, 0)..shuffleRest();
      m.add(s('x'));
      expect(m.unshuffle(), isFalse);
    });

    test('guardar y leer la cola', () {
      final m = q(5, 3);
      final j = m.snapshot(positionSec: 42, durationSec: 200, max: 4);
      final r = QueueManager.parse(j)!;
      expect(r.songs.length, 4);
      expect(r.index, 3);
      expect(r.position, 42);
      expect(r.duration, 200);
      expect(QueueManager.parse({'s': []}), isNull);
      expect(QueueManager.parse({'i': 99, 's': j['s']})!.index, 3);
    });

    test('la posición suelta solo vale para la misma canción', () {
      final list = q(3, 0).songs;
      final ok = {'i': 1, 'k': QueueManager.posKey(list[1]), 'p': 7};
      expect(QueueManager.parsePos(ok, list)!.position, 7);
      expect(QueueManager.parsePos({...ok, 'k': 'otra'}, list), isNull);
      expect(QueueManager.parsePos({...ok, 'i': 5}, list), isNull);
    });
  });

  group('SleepTimer', () {
    final t0 = DateTime(2026, 1, 1, 22);

    test('cuenta, baja el volumen al final y apaga', () {
      final st = SleepTimer();
      expect(st.set(const Duration(minutes: 10), now: t0), '10:00');
      final a = st.tick(t0.add(const Duration(minutes: 5)));
      expect(a.label, '5:00');
      expect(a.volume, isNull);
      final b = st.tick(t0.add(const Duration(minutes: 9, seconds: 45)));
      expect(b.volume, closeTo(0.5, 0.01));
      final c = st.tick(t0.add(const Duration(minutes: 10)));
      expect(c.fire, isTrue);
      expect(c.stop, isTrue);
      expect(st.active, isFalse);
      expect(st.tick(t0).stop, isTrue);
    });

    test('al terminar la canción y apagar', () {
      final st = SleepTimer();
      expect(st.set(null, atEnd: true, now: t0), 'Al terminar la canción');
      expect(st.endOfSong, isTrue);
      expect(st.at, isNull);
      expect(st.set(null, now: t0), isNull);
      expect(st.active, isFalse);
    });
  });

  group('StallWatchdog', () {
    test('escala: pedir sonido, recargar dos veces y saltar', () {
      final w = StallWatchdog();
      final acts = [
        for (var i = 0; i < 8; i++)
          w.check(
              watching: true,
              pos: const Duration(seconds: 10),
              playing: false,
              away: false)
      ];
      expect(acts, [
        StallAction.none, // la primera revisión fija la posición
        StallAction.askFocus,
        StallAction.none,
        StallAction.reload,
        StallAction.none,
        StallAction.reload,
        StallAction.none,
        StallAction.skip,
      ]);
      expect(w.stuck, 0);
    });

    test('si avanza, fuera de la app o sin vigilar, no hace nada', () {
      final w = StallWatchdog();
      var p = Duration.zero;
      for (var i = 0; i < 10; i++) {
        p += const Duration(seconds: 4);
        expect(w.check(watching: true, pos: p, playing: true, away: false),
            StallAction.none);
      }
      for (var i = 0; i < 10; i++) {
        expect(w.check(watching: true, pos: p, playing: false, away: true),
            StallAction.none);
      }
      w.stuck = 5;
      expect(w.check(watching: false, pos: p, playing: false, away: false),
          StallAction.none);
      expect(w.stuck, 0);
    });

    test('con la pantalla apagada recarga a ~1 y ~2 min, y luego cada ~1 min', () {
      final w = StallWatchdog();
      const p = Duration(seconds: 30);
      final reloads = <int>[];
      for (var i = 1; i <= 60; i++) {
        final a = w.check(watching: true, pos: p, playing: false, away: true);
        if (a == StallAction.awayReload) reloads.add(i);
        expect(a == StallAction.skip, isFalse);
      }
      expect(reloads, [15, 30, 45, 60]);
    });

    test('si el video avanza fuera de la app, la cuenta vuelve a cero', () {
      final w = StallWatchdog();
      var p = const Duration(seconds: 30);
      for (var i = 0; i < 14; i++) {
        w.check(watching: true, pos: p, playing: false, away: true);
      }
      p += const Duration(seconds: 2);
      w.check(watching: true, pos: p, playing: true, away: true);
      expect(w.awayStuck, 0);
    });
  });

  group('VolumeMixer', () {
    test('manda el más bajo y aplica «Volumen parejo»', () {
      final v = VolumeMixer()
        ..duck = 0.22
        ..sleep = 0.5
        ..norm = 0.8;
      expect(v.target, closeTo(0.176, 0.001));
      v.recording = true; // grabando: sin parejo ni fundidos
      v.edge = 0.1;
      expect(v.target, 0.22);
    });

    test('no repite cambios mínimos, sí los extremos', () {
      final v = VolumeMixer();
      expect(v.next(), isNull); // ya está en 1
      v.sleep = 0.98;
      expect(v.next(), isNull);
      v.sleep = 0.5;
      expect(v.next(), 0.5);
      v.sleep = 0;
      expect(v.next(), 0);
      v.invalidate();
      expect(v.next(), 0);
    });

    test('fundidos de entrada y salida', () {
      final v = VolumeMixer()..fadeIn = true;
      v.edgeFade(Duration.zero, const Duration(minutes: 3),
          inMs: 2000, outMs: 4000, canFadeOut: true);
      expect(v.edge, 0.3);
      v.edgeFade(const Duration(seconds: 2), const Duration(minutes: 3),
          inMs: 2000, outMs: 4000, canFadeOut: true);
      expect(v.edge, 1);
      expect(v.fadeIn, isFalse);
      v.edgeFade(const Duration(minutes: 2, seconds: 58),
          const Duration(minutes: 3),
          inMs: 2000, outMs: 4000, canFadeOut: true);
      expect(v.edge, closeTo(0.65, 0.01));
      v.edgeFade(const Duration(minutes: 2, seconds: 58),
          const Duration(minutes: 3),
          inMs: 2000, outMs: 4000, canFadeOut: false);
      expect(v.edge, 1);
    });
  });

  group('WatchdogSwitch', () {
    test('solo corre si debe sonar o hay una llamada', () async {
      var ticks = 0;
      final w = WatchdogSwitch(const Duration(milliseconds: 10), () => ticks++);
      w.sync(wantPlay: false, interrupted: false);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(w.running, isFalse);
      expect(ticks, 0);

      w.sync(wantPlay: true, interrupted: false);
      await Future<void>.delayed(const Duration(milliseconds: 45));
      expect(w.running, isTrue);
      expect(ticks, greaterThanOrEqualTo(2));

      // En pausa por llamada sigue vigilando para retomar al colgar.
      w.sync(wantPlay: false, interrupted: true);
      expect(w.running, isTrue);

      w.sync(wantPlay: false, interrupted: false);
      final before = ticks;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(w.running, isFalse);
      expect(ticks, before);
    });

    test('encenderlo dos veces no crea dos relojes', () async {
      var ticks = 0;
      final w = WatchdogSwitch(const Duration(milliseconds: 20), () => ticks++);
      w.sync(wantPlay: true, interrupted: false);
      w.sync(wantPlay: true, interrupted: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      w.sync(wantPlay: false, interrupted: false);
      expect(ticks, lessThanOrEqualTo(3));
    });
  });
}
