import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:core_json/src/json_index.dart';

/// Finds nodes whose key or scalar value contains [query].
///
/// Matches raw bytes, ASCII case-insensitively, without decoding any
/// strings, so it scans a 10 MB document in tens of milliseconds.
Int32List searchJson(JsonIndex index, String query, {int limit = 10000}) => _search(
  bytes: index.bytes,
  types: index.types,
  keyStarts: index.keyStarts,
  keyEnds: index.keyEnds,
  valueStarts: index.valueStarts,
  valueEnds: index.valueEnds,
  count: index.count,
  query: query,
  limit: limit,
);

/// Same as [searchJson] but on a background isolate.
Future<Int32List> searchJsonInBackground(JsonIndex index, String query, {int limit = 10000}) {
  final bytes = index.bytes;
  final types = index.types;
  final ks = index.keyStarts;
  final ke = index.keyEnds;
  final vs = index.valueStarts;
  final ve = index.valueEnds;
  final count = index.count;
  return Isolate.run(
    () => _search(
      bytes: bytes,
      types: types,
      keyStarts: ks,
      keyEnds: ke,
      valueStarts: vs,
      valueEnds: ve,
      count: count,
      query: query,
      limit: limit,
    ),
    debugName: 'json-search',
  );
}

Int32List _search({
  required Uint8List bytes,
  required Uint8List types,
  required Int32List keyStarts,
  required Int32List keyEnds,
  required Int32List valueStarts,
  required Int32List valueEnds,
  required int count,
  required String query,
  required int limit,
}) {
  final q = utf8.encode(query.toLowerCase());
  if (q.isEmpty) return Int32List(0);
  final out = <int>[];

  bool contains(int s, int e) {
    final n = q.length;
    final last = e - n;
    final first = q[0];
    outer:
    for (var i = s; i <= last; i++) {
      var c = bytes[i];
      if (c >= 0x41 && c <= 0x5A) c += 32;
      if (c != first) continue;
      for (var k = 1; k < n; k++) {
        var d = bytes[i + k];
        if (d >= 0x41 && d <= 0x5A) d += 32;
        if (d != q[k]) continue outer;
      }
      return true;
    }
    return false;
  }

  for (var i = 0; i < count; i++) {
    final ks = keyStarts[i];
    if (ks >= 0 && contains(ks, keyEnds[i])) {
      out.add(i);
    } else if (types[i] > JsonType.array && contains(valueStarts[i], valueEnds[i])) {
      out.add(i);
    }
    if (out.length >= limit) break;
  }
  return Int32List.fromList(out);
}
