import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/db/app_database.dart';
import 'package:rockplay/services/db/row_store.dart';
import 'package:rockplay/services/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Datos como los de un teléfono con uso: 3.000 escuchas, 500 favoritos,
/// listas, cola y chat, con tildes, comillas, llaves, emojis y vacíos.
Map<String, Object> _phone() {
  String song(int i) => jsonEncode({
        'title': 'Canción «$i» "en vivo" [remix], {demo} \\ 🎸',
        'artist': i.isEven ? 'Aterciopelados' : 'AC/DC, y otros',
        'videoId': 'v$i',
      });
  return {
    'favorites': [for (var i = 0; i < 500; i++) song(i)],
    'g_favorites': <String>[],
    'history': [for (var i = 0; i < 100; i++) song(i)],
    'plays_v1': jsonEncode([
      for (var i = 0; i < 3000; i++) [1700000000000 + i, 'Artista, $i', 'T[$i]']
    ]),
    'playlists_v1': jsonEncode([
      for (var l = 0; l < 8; l++)
        {
          'id': '$l',
          'name': 'Lista $l',
          'songs': [for (var i = 0; i < 40; i++) jsonDecode(song(i))]
        }
    ]),
    'g_plays_v1': '[]',
    'queue_v1': jsonEncode({'i': 2, 's': [1, 2, 3]}),
    'assistant_chat_v1': '[ {"r": "u"} , 1 ]',
    'concerts_cache_v1': '',
  };
}

Future<void> _writeFiles(Directory dir, Map<String, Object> data) async {
  dir.createSync(recursive: true);
  for (final e in data.entries) {
    await File('${dir.path}/${e.key}.json').writeAsString(jsonEncode(
        {'t': e.value is List ? 'l' : 's', 'v': e.value}));
  }
}

void _expectAll(SharedPreferences h, Map<String, Object> data) {
  for (final e in data.entries) {
    expect(h.get(e.key), e.value, reason: e.key);
  }
}

void main() {
  late Directory base, dir;
  late File file;
  late SharedPreferences sp;
  final open = <RowStore>[];

  Future<RowStore> rows() async {
    final r = (await RowStore.open(file))!;
    open.add(r);
    return r;
  }

  Future<void> closeAll() async {
    for (final r in open) {
      await r.close();
    }
    open.clear();
  }

  setUp(() async {
    base = await Directory.systemTemp.createTemp('row_store');
    dir = Directory('${base.path}/prefs_big');
    file = File('${base.path}/db/rockplay.db');
    SharedPreferences.setMockInitialValues({'app_style': 'cristal'});
    sp = await SharedPreferences.getInstance();
  });
  tearDown(() async {
    await closeAll();
    await base.delete(recursive: true);
  });

  test('pasa todo de los archivos a la base sin perder nada', () async {
    final data = _phone();
    await _writeFiles(dir, data);
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    _expectAll(h, data);
    // Queda una copia intacta de los archivos de antes.
    final keep = Directory('${dir.path}_antes_de_db');
    expect(keep.listSync().length, data.length);

    // Al volver a abrir se lee de la base, aunque no haya archivos.
    await closeAll();
    dir.deleteSync(recursive: true);
    final r = await rows();
    expect(r.imported, isTrue);
    final h2 = (await HybridPrefs.open(sp, dir, rows: r))!;
    _expectAll(h2, data);
    expect(h2.getString('app_style'), 'cristal');
  });

  test('los cambios quedan guardados al cerrar y abrir', () async {
    final data = _phone();
    await _writeFiles(dir, data);
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    final hist = ['nueva', ...h.getStringList('history')!]..removeLast();
    final plays = [...jsonDecode(h.getString('plays_v1')!) as List, [9, 'a', 'b']];
    await h.setStringList('history', hist);
    await h.setString('plays_v1', jsonEncode(plays));
    await h.remove('queue_v1');
    // Dos seguidas sin esperar: gana la última.
    final one = h.setStringList('favorites', ['a']);
    final two = h.setStringList('favorites', ['b', 'c']);
    await Future.wait([one, two]);
    await closeAll();

    final h2 = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    expect(h2.getStringList('history'), hist);
    expect(jsonDecode(h2.getString('plays_v1')!), plays);
    expect(h2.containsKey('queue_v1'), isFalse);
    expect(h2.getStringList('favorites'), ['b', 'c']);
  });

  test('lo que seguía en SharedPreferences también pasa', () async {
    SharedPreferences.setMockInitialValues({
      'plays_v1': '[1,2,3]',
      'favorites': ['x'],
    });
    sp = await SharedPreferences.getInstance();
    await HybridPrefs.open(sp, dir, rows: await rows());
    expect(sp.containsKey('plays_v1'), isFalse);
    await closeAll();
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    expect(h.getString('plays_v1'), '[1,2,3]');
    expect(h.getStringList('favorites'), ['x']);
  });

  test('si la base se daña, se recupera de los archivos de respaldo', () async {
    final data = _phone();
    await _writeFiles(dir, data);
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    await h.setStringList('favorites', ['recién agregada']);
    await h.remove('queue_v1');
    await h.backup();
    await closeAll();
    for (final end in ['-wal', '-shm']) {
      final f = File('${file.path}$end');
      if (f.existsSync()) f.deleteSync();
    }
    await file.writeAsString('esto no es una base de datos ' * 200);

    final r = await rows();
    expect(r.imported, isFalse);
    final h2 = (await HybridPrefs.open(sp, dir, rows: r))!;
    expect(h2.getStringList('favorites'), ['recién agregada']);
    expect(h2.containsKey('queue_v1'), isFalse);
    expect(h2.get('plays_v1'), data['plays_v1']);
    expect(File('${file.path}.danada').existsSync(), isTrue);
  });

  test('si un día la base no abre, lo de ese día no se pierde', () async {
    await _writeFiles(dir, {'favorites': <String>['a'], 'history': <String>['h']});
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    await h.setStringList('history', ['h2']); // aún sin respaldo
    await closeAll();
    // Sesión sin base.
    final sin = (await HybridPrefs.open(sp, dir))!;
    await sin.setStringList('favorites', ['a', 'b']);
    // Vuelve la base: toma lo nuevo y conserva lo que solo ella tenía.
    final h2 = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    expect(h2.getStringList('favorites'), ['a', 'b']);
    expect(h2.getStringList('history'), ['h2']);
  });

  test('si falla al escribir en la base, queda en el archivo', () async {
    await _writeFiles(dir, {'favorites': <String>['a']});
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    await closeAll(); // la base deja de responder
    await h.setStringList('favorites', ['a', 'z']);
    expect(h.getStringList('favorites'), ['a', 'z']);
    final h2 = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    expect(h2.getStringList('favorites'), ['a', 'z']);
  });

  test('un archivo ilegible se aparta y no frena el resto', () async {
    await _writeFiles(dir, {'favorites': <String>['a']});
    await File('${dir.path}/history.json').writeAsString('{"t":"l","v":[');
    final h = (await HybridPrefs.open(sp, dir, rows: await rows()))!;
    expect(h.getStringList('favorites'), ['a']);
    expect(File('${dir.path}/history.json.danado').existsSync(), isTrue);
  });

  test('miles de cambios al azar: la base siempre queda igual', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final r = await RowStore.of(db);
    final rnd = Random(7);
    var l = <String>[];
    for (var i = 0; i < 1500; i++) {
      switch (rnd.nextInt(6)) {
        case 0 || 1:
          l = ['i$i', ...l];
        case 2:
          l = [...l, 'f$i'];
        case 3 when l.isNotEmpty:
          l = [...l]..removeAt(rnd.nextInt(l.length));
        case 4 when l.length > 2:
          final at = rnd.nextInt(l.length);
          l = [...l]..insertAll(at, ['m$i', 'n$i']);
        case 5 when l.isNotEmpty:
          l = [...l];
          l.insert(0, l.removeAt(rnd.nextInt(l.length)));
      }
      if (l.length > 60) l = l.take(40).toList();
      await r.put('history', l);
      if (i % 100 == 99) {
        expect((await RowStore.of(db)).values()['history'], l, reason: '$i');
      }
    }
    await db.close();
  });

  test('sin hueco entre dos filas vuelve a numerar', () {
    final c = Change.of([(ord: 1, body: 'a'), (ord: 2, body: 'c')], ['a', 'b', 'c']);
    expect([for (final x in c.rows) x.body], ['a', 'b', 'c']);
    expect(c.added.length, 3);
    final o = [for (final x in c.rows) x.ord];
    expect(o, [...o]..sort());
  });

  test('agregar una escucha escribe una sola fila', () {
    final old = [for (var i = 0; i < 3000; i++) (ord: i * 10, body: '$i')];
    final c = Change.of(old, [for (final r in old) r.body, 'nueva']);
    expect(c.added.length, 1);
    expect(c.from, isNull);
  });

  test('un texto se parte solo si al unirlo queda idéntico', () {
    for (final s in [
      '[]', '[1]', '[ 1 , 2 ]', r'["a,]\"",{"b":[1,2]}]', '[[1,2],[3]]',
      '', '{}', 'hola', '[', ']', '[1', '["a]', '[]]', '[1],[2]', '[}{]',
    ]) {
      final (k, p) = RowStore.split(s);
      expect(RowStore.join(k, p), s);
    }
    expect(RowStore.split(r'["a,]\"",{"b":[1,2]}]').$2.length, 2);
  });

  test('solo se descarta la base si está dañada', () {
    expect(RowStore.damaged('SqliteException(26): not a database'), isTrue);
    expect(RowStore.damaged('SqliteException(267): malformed'), isTrue);
    expect(RowStore.damaged('SqliteException(13): disk is full'), isFalse);
    expect(RowStore.damaged('SqliteException(5): locked'), isFalse);
    expect(RowStore.damaged('otro error'), isFalse);
  });
}
