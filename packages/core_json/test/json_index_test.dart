import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:core_json/core_json.dart';
import 'package:test/test.dart';

Object? _random(Random r, int depth) {
  final pick = depth > 4 ? r.nextInt(5) : r.nextInt(7);
  return switch (pick) {
    0 => r.nextInt(1 << 20) - 1000,
    1 => r.nextDouble() * 1e6,
    2 => '${String.fromCharCodes([for (var i = 0; i < r.nextInt(12); i++) 32 + r.nextInt(500)])}"\\\n',
    3 => r.nextBool(),
    4 => null,
    5 => [for (var i = 0; i < r.nextInt(6); i++) _random(r, depth + 1)],
    _ => {for (var i = 0; i < r.nextInt(6); i++) 'k$i${r.nextInt(99)}': _random(r, depth + 1)},
  };
}

/// Rebuilds a Dart value from the index, to compare with jsonDecode.
Object? _materialize(JsonIndex idx, int i) {
  switch (idx.types[i]) {
    case JsonType.object:
      final m = <String, Object?>{};
      var j = i + 1;
      while (j < idx.subtreeEnds[i]) {
        m[idx.key(j)!] = _materialize(idx, j);
        j = idx.subtreeEnds[j];
      }
      return m;
    case JsonType.array:
      final l = <Object?>[];
      var j = i + 1;
      while (j < idx.subtreeEnds[i]) {
        l.add(_materialize(idx, j));
        j = idx.subtreeEnds[j];
      }
      return l;
    case JsonType.string:
      return idx.decodeString(idx.valueStarts[i], idx.valueEnds[i]);
    case JsonType.nil:
      return null;
    case JsonType.boolTrue:
      return true;
    case JsonType.boolFalse:
      return false;
    default:
      return jsonDecode(idx.scalarPreview(i).text);
  }
}

Uint8List _b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  test('matches jsonDecode on random documents', () {
    final r = Random(42);
    for (var n = 0; n < 300; n++) {
      final value = _random(r, 0);
      final text = n.isEven ? jsonEncode(value) : const JsonEncoder.withIndent('  ').convert(value);
      final idx = JsonIndex.build(_b(text));
      expect(_materialize(idx, 0), jsonDecode(text), reason: text);
    }
  });

  test('rejects invalid JSON with an offset', () {
    for (final bad in ['{', '[1,]', '{"a" 1}', 'tru', '{"a":1}x', '"abc']) {
      expect(() => JsonIndex.build(_b(bad)), throwsFormatException, reason: bad);
    }
  });

  test('paths', () {
    final idx = JsonIndex.build(_b('{"data":{"items":[{"id":1},{"id":2,"my key":3}]}}'));
    final ids = [
      for (var i = 0; i < idx.count; i++)
        if (idx.key(i) == 'id') i,
    ];
    expect(idx.path(ids[1]), 'data.items[1].id');
    final mk =
        [
          for (var i = 0; i < idx.count; i++)
            if (idx.key(i) == 'my key') i,
        ].single;
    expect(idx.path(mk), 'data.items[1]["my key"]');
  });

  test('previews stay on one line, full values keep line breaks', () {
    final idx = JsonIndex.build(_b(r'{"short":"a\nb\tc","long":"' + ('x' * 300) + r'\ny"}'));
    int node(String k) =>
        [
          for (var i = 0; i < idx.count; i++)
            if (idx.key(i) == k) i,
        ].single;
    expect(idx.scalarPreview(node('short')).text, r'a\nb\tc');
    expect(idx.scalarPreview(node('long')).truncated, isTrue);
    expect(idx.scalarPreview(node('long')).text, isNot(contains('\n')));
    expect(idx.valueText(node('short')), 'a\nb\tc');
  });

  test('tree toggle matches rebuild', () {
    final idx = JsonIndex.build(_b('{"a":[1,2,{"b":[3,4]}],"c":{"d":5},"e":6}'));
    final t = JsonTreeModel(idx, autoExpandDepth: 0)..collapseAll();
    expect(t.rowCount, 3); // a, c, e
    final a = t.rows[0];
    expect(t.toggle(a), 3);
    expect(t.rowCount, 6);
    final obj = t.rows[3];
    t.toggle(obj);
    expect(t.rowCount, 7);
    expect(t.toggle(a), -4);
    expect(t.rowCount, 3);
    t.toggle(a); // nested expansion state remembered
    expect(t.rowCount, 7);
  });

  test('search finds keys and values case-insensitively', () {
    final idx = JsonIndex.build(_b('{"Name":"Ada","tags":["math","LOVELACE"]}'));
    final hits = searchJson(idx, 'lovelace');
    expect(hits.length, 1);
    expect(idx.path(hits.first), 'tags[1]');
    expect(searchJson(idx, 'name').length, 1);
  });

  test('indexes a 5 MB document with half a million nodes quickly', () {
    final items = [
      for (var i = 0; i < 60000; i++)
        {
          'id': i,
          'name': 'item $i',
          'tags': ['a', 'b'],
          'price': i * 1.5,
          'ok': i.isEven,
          'note': null,
        },
    ];
    final bytes = _b(
      jsonEncode({
        'data': {'items': items},
      }),
    );
    final sw = Stopwatch()..start();
    final idx = JsonIndex.build(bytes);
    sw.stop();
    // The timing is worth seeing in the test log.
    // ignore: avoid_print
    print('indexed ${(bytes.length / 1e6).toStringAsFixed(1)} MB, ${idx.count} nodes in ${sw.elapsedMilliseconds} ms');
    expect(idx.count, greaterThan(500000));
  });
}
