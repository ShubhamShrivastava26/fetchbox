import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

/// Node kinds, stored as bytes in [JsonIndex.types].
abstract final class JsonType {
  static const int object = 0;
  static const int array = 1;
  static const int string = 2;
  static const int number = 3;
  static const int boolTrue = 4;
  static const int boolFalse = 5;
  static const int nil = 6;

  static bool isContainer(int t) => t <= array;
}

/// A flat, pre-order index of every JSON value in a document.
///
/// Node `i`'s descendants are exactly `i + 1 .. subtreeEnd[i] - 1`, so
/// collapsing a node is a single jump.
final class JsonIndex {
  JsonIndex._({
    required this.bytes,
    required this.count,
    required this.types,
    required this.depths,
    required this.parents,
    required this.keyStarts,
    required this.keyEnds,
    required this.valueStarts,
    required this.valueEnds,
    required this.subtreeEnds,
    required this.childCounts,
    required this.ordinals,
  });

  final Uint8List bytes;
  final int count;
  final Uint8List types;
  final Int32List depths;
  final Int32List parents;

  /// Byte range of the key's contents (inside the quotes); -1 if none.
  final Int32List keyStarts;
  final Int32List keyEnds;

  /// Strings: inside the quotes. Containers: from the bracket to past the
  /// closing bracket. Others: the literal token.
  final Int32List valueStarts;
  final Int32List valueEnds;
  final Int32List subtreeEnds;
  final Int32List childCounts;

  /// Position of each node within its parent (array index or key order).
  final Int32List ordinals;

  int get sizeBytes => bytes.length;

  /// Builds the index on a background isolate. `Isolate.run` hands the
  /// result back with `Isolate.exit`, which transfers the typed arrays
  /// without copying them.
  static Future<JsonIndex> buildInBackground(Uint8List bytes) =>
      Isolate.run(() => JsonIndex.build(bytes), debugName: 'json-index');

  /// Single pass over [bytes]. Throws [FormatException] with an offset if
  /// the input is not valid JSON.
  static JsonIndex build(Uint8List bytes) => _Builder(bytes).run();

  bool isContainer(int i) => JsonType.isContainer(types[i]);

  bool hasKey(int i) => keyStarts[i] >= 0;

  String? key(int i) {
    final s = keyStarts[i];
    if (s < 0) return null;
    return decodeString(s, keyEnds[i]);
  }

  /// Position of node [i] within its parent array (or object).
  int indexInParent(int i) => ordinals[i];

  /// Decodes a string slice, handling escapes only when present.
  String decodeString(int start, int end) {
    for (var k = start; k < end; k++) {
      if (bytes[k] == 0x5C) {
        final raw = utf8.decode(Uint8List.sublistView(bytes, start, end), allowMalformed: true);
        try {
          return jsonDecode('"$raw"') as String;
        } on FormatException {
          return raw;
        }
      }
    }
    return utf8.decode(Uint8List.sublistView(bytes, start, end), allowMalformed: true);
  }

  /// Text of a scalar for display. Long strings are cut at [maxBytes];
  /// the record says whether that happened.
  ({String text, bool truncated}) scalarPreview(int i, {int maxBytes = 240}) {
    final s = valueStarts[i];
    final e = valueEnds[i];
    if (types[i] != JsonType.string) {
      return (text: latin1.decode(Uint8List.sublistView(bytes, s, e)), truncated: false);
    }
    if (e - s <= maxBytes) return (text: _oneLine(decodeString(s, e)), truncated: false);
    var cut = s + maxBytes;
    while (cut > s && (bytes[cut] & 0xC0) == 0x80) {
      cut--; // don't split a UTF-8 sequence
    }
    return (text: _oneLine(decodeString(s, cut)), truncated: true);
  }

  /// Tree rows are one line tall, so line breaks and tabs are shown escaped.
  static String _oneLine(String s) =>
      s.contains(RegExp('[\n\r\t]')) ? s.replaceAll('\n', r'\n').replaceAll('\r', r'\r').replaceAll('\t', r'\t') : s;

  /// The full value: decoded string for strings, JSON text otherwise.
  /// Containers are pretty-printed when they are small enough.
  String valueText(int i, {bool pretty = true}) {
    final s = valueStarts[i];
    final e = valueEnds[i];
    if (types[i] == JsonType.string) return decodeString(s, e);
    final raw = utf8.decode(Uint8List.sublistView(bytes, s, e), allowMalformed: true);
    if (!isContainer(i) || !pretty || e - s > 2 * 1024 * 1024) return raw;
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
    } on FormatException {
      return raw;
    }
  }

  /// A JavaScript-style path, e.g. `data.items[3].id`.
  String path(int i) {
    final segments = <String>[];
    var n = i;
    while (n > 0) {
      final p = parents[n];
      if (p < 0) break;
      if (types[p] == JsonType.array) {
        segments.add('[${indexInParent(n)}]');
      } else {
        final k = key(n) ?? '';
        segments.add(_identifier.hasMatch(k) ? '.$k' : '[${jsonEncode(k)}]');
      }
      n = p;
    }
    final out = segments.reversed.join();
    if (out.isEmpty) return r'$';
    return out.startsWith('.') ? out.substring(1) : out;
  }

  static final _identifier = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$');
}

final class _Builder {
  _Builder(this.b) {
    _cap = (b.length ~/ 6).clamp(64, 1 << 26);
    _alloc(_cap);
  }

  final Uint8List b;
  int _cap = 0;
  int _n = 0;
  int _pos = 0;

  late Uint8List _types;
  late Int32List _depths;
  late Int32List _parents;
  late Int32List _ks;
  late Int32List _ke;
  late Int32List _vs;
  late Int32List _ve;
  late Int32List _ends;
  late Int32List _children;
  late Int32List _ord;

  void _alloc(int cap) {
    _types = Uint8List(cap);
    _depths = Int32List(cap);
    _parents = Int32List(cap);
    _ks = Int32List(cap);
    _ke = Int32List(cap);
    _vs = Int32List(cap);
    _ve = Int32List(cap);
    _ends = Int32List(cap);
    _children = Int32List(cap);
    _ord = Int32List(cap);
  }

  void _grow() {
    final cap = _cap * 2;
    Int32List g(Int32List old) => Int32List(cap)..setRange(0, _n, old);
    _types = Uint8List(cap)..setRange(0, _n, _types);
    _depths = g(_depths);
    _parents = g(_parents);
    _ks = g(_ks);
    _ke = g(_ke);
    _vs = g(_vs);
    _ve = g(_ve);
    _ends = g(_ends);
    _children = g(_children);
    _ord = g(_ord);
    _cap = cap;
  }

  Never _fail(String msg) => throw FormatException(msg, null, _pos);

  void _ws() {
    final len = b.length;
    while (_pos < len) {
      final c = b[_pos];
      if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09) {
        _pos++;
      } else {
        return;
      }
    }
  }

  /// Returns the offset of the closing quote; [_pos] must be on the opening one.
  int _string() {
    var i = _pos + 1;
    final len = b.length;
    while (i < len) {
      final c = b[i];
      if (c == 0x22) return i;
      if (c == 0x5C) {
        i += 2;
      } else {
        if (c < 0x20) {
          _pos = i;
          _fail('Control character in string');
        }
        i++;
      }
    }
    _fail('Unterminated string');
  }

  int _add(int type, int depth, int parent, int ks, int ke) {
    if (_n == _cap) _grow();
    final i = _n++;
    _types[i] = type;
    _depths[i] = depth;
    _parents[i] = parent;
    _ks[i] = ks;
    _ke[i] = ke;
    _children[i] = 0;
    _ends[i] = i + 1;
    if (parent >= 0) {
      _ord[i] = _children[parent]++;
    } else {
      _ord[i] = 0;
    }
    return i;
  }

  JsonIndex run() {
    // Skip a UTF-8 BOM.
    if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) _pos = 3;
    final stack = <int>[];
    var ks = -1;
    var ke = -1;
    const value = 0;
    const key = 1;
    const after = 2;
    var state = value;

    while (true) {
      _ws();
      if (state == value) {
        if (_pos >= b.length) _fail('Unexpected end of input');
        final parent = stack.isEmpty ? -1 : stack.last;
        final depth = stack.length;
        final c = b[_pos];
        switch (c) {
          case 0x7B || 0x5B: // { [
            final isObj = c == 0x7B;
            final node = _add(isObj ? JsonType.object : JsonType.array, depth, parent, ks, ke);
            _vs[node] = _pos;
            _pos++;
            _ws();
            if (_pos < b.length && b[_pos] == (isObj ? 0x7D : 0x5D)) {
              _pos++;
              _ve[node] = _pos;
              state = after;
            } else {
              stack.add(node);
              state = isObj ? key : value;
            }
          case 0x22: // "
            final node = _add(JsonType.string, depth, parent, ks, ke);
            final end = _string();
            _vs[node] = _pos + 1;
            _ve[node] = end;
            _pos = end + 1;
            state = after;
          case 0x74: // true
            _literal('true');
            final node = _add(JsonType.boolTrue, depth, parent, ks, ke);
            _vs[node] = _pos - 4;
            _ve[node] = _pos;
            state = after;
          case 0x66: // false
            _literal('false');
            final node = _add(JsonType.boolFalse, depth, parent, ks, ke);
            _vs[node] = _pos - 5;
            _ve[node] = _pos;
            state = after;
          case 0x6E: // null
            _literal('null');
            final node = _add(JsonType.nil, depth, parent, ks, ke);
            _vs[node] = _pos - 4;
            _ve[node] = _pos;
            state = after;
          default:
            if (c == 0x2D || (c >= 0x30 && c <= 0x39)) {
              final start = _pos;
              _pos++;
              while (_pos < b.length) {
                final d = b[_pos];
                if ((d >= 0x30 && d <= 0x39) || d == 0x2E || d == 0x65 || d == 0x45 || d == 0x2B || d == 0x2D) {
                  _pos++;
                } else {
                  break;
                }
              }
              final node = _add(JsonType.number, depth, parent, ks, ke);
              _vs[node] = start;
              _ve[node] = _pos;
              state = after;
            } else {
              _fail('Unexpected character "${String.fromCharCode(c)}"');
            }
        }
        ks = -1;
        ke = -1;
      } else if (state == key) {
        if (_pos >= b.length || b[_pos] != 0x22) _fail('Expected a key');
        final end = _string();
        ks = _pos + 1;
        ke = end;
        _pos = end + 1;
        _ws();
        if (_pos >= b.length || b[_pos] != 0x3A) _fail('Expected ":"');
        _pos++;
        state = value;
      } else {
        if (stack.isEmpty) {
          if (_pos < b.length) _fail('Unexpected data after the end');
          break;
        }
        if (_pos >= b.length) _fail('Unexpected end of input');
        final top = stack.last;
        final c = b[_pos];
        final isObj = _types[top] == JsonType.object;
        if (c == 0x2C) {
          _pos++;
          state = isObj ? key : value;
        } else if (c == (isObj ? 0x7D : 0x5D)) {
          _pos++;
          _ve[top] = _pos;
          _ends[top] = _n;
          stack.removeLast();
          state = after;
        } else {
          _fail(isObj ? 'Expected "," or "}"' : 'Expected "," or "]"');
        }
      }
    }

    Int32List trim(Int32List l) => Int32List.fromList(Int32List.sublistView(l, 0, _n));
    return JsonIndex._(
      bytes: b,
      count: _n,
      types: Uint8List.fromList(Uint8List.sublistView(_types, 0, _n)),
      depths: trim(_depths),
      parents: trim(_parents),
      keyStarts: trim(_ks),
      keyEnds: trim(_ke),
      valueStarts: trim(_vs),
      valueEnds: trim(_ve),
      subtreeEnds: trim(_ends),
      childCounts: trim(_children),
      ordinals: trim(_ord),
    );
  }

  void _literal(String word) {
    if (_pos + word.length > b.length) _fail('Unexpected end of input');
    for (var k = 0; k < word.length; k++) {
      if (b[_pos + k] != word.codeUnitAt(k)) _fail('Invalid literal');
    }
    _pos += word.length;
  }
}
