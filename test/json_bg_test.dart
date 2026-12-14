import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/json_bg.dart';

void main() {
  test('lo pequeño se lee directo y lo grande aparte, con el mismo resultado', () async {
    expect(JsonBg.goesAside('{"a":1}'), isFalse);
    expect(await JsonBg.decode('{"a":1}'), {'a': 1});
    final big = '{${List.generate(3000, (i) => '"k$i":[$i,1]').join(',')}}';
    expect(JsonBg.goesAside(big), isTrue);
    final m = await JsonBg.decode(big) as Map;
    expect(m.length, 3000);
    expect(m['k42'], [42, 1]);
  });
}
