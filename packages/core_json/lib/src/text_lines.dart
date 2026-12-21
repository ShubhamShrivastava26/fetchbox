import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

/// Turns a response body into display lines for the Raw tab: pretty-prints
/// JSON when it's small enough, then hard-wraps very long lines so a
/// fixed-extent list can render them.
Future<List<String>> bodyToLines(Uint8List bytes, {bool pretty = true, int wrapAt = 160}) =>
    Isolate.run(() => bodyToLinesSync(bytes, pretty: pretty, wrapAt: wrapAt), debugName: 'raw-lines');

List<String> bodyToLinesSync(Uint8List bytes, {bool pretty = true, int wrapAt = 160}) {
  var text = utf8.decode(bytes, allowMalformed: true);
  if (pretty && bytes.length <= 4 * 1024 * 1024) {
    final t = text.trimLeft();
    if (t.startsWith('{') || t.startsWith('[')) {
      try {
        text = const JsonEncoder.withIndent('  ').convert(jsonDecode(text));
      } on FormatException {
        // not JSON after all; show as-is
      }
    }
  }
  final out = <String>[];
  for (final line in const LineSplitter().convert(text)) {
    if (line.length <= wrapAt) {
      out.add(line);
    } else {
      for (var i = 0; i < line.length; i += wrapAt) {
        out.add(line.substring(i, i + wrapAt > line.length ? line.length : i + wrapAt));
      }
    }
  }
  return out;
}
