import 'package:core_model/core_model.dart';

/// Splits a URL into the part before `?`, the query, and a `#fragment`.
/// Works on raw text with `{{vars}}`, which `Uri.parse` would mangle.
({String base, String query, String fragment}) splitUrl(String url) {
  var rest = url;
  var fragment = '';
  final hash = rest.indexOf('#');
  if (hash >= 0) {
    fragment = rest.substring(hash);
    rest = rest.substring(0, hash);
  }
  final q = rest.indexOf('?');
  if (q < 0) return (base: rest, query: '', fragment: fragment);
  return (base: rest.substring(0, q), query: rest.substring(q + 1), fragment: fragment);
}

String _decode(String s) {
  try {
    return Uri.decodeQueryComponent(s);
  } on Object {
    return s;
  }
}

/// Query string → editable rows (decoded for display).
List<KeyValue> parseQueryParams(String url) {
  final query = splitUrl(url).query;
  if (query.isEmpty) return const [];
  return [
    for (final part in query.split('&'))
      if (part.isNotEmpty)
        () {
          final eq = part.indexOf('=');
          return eq < 0
              ? KeyValue(key: _decode(part), value: '')
              : KeyValue(key: _decode(part.substring(0, eq)), value: _decode(part.substring(eq + 1)));
        }(),
  ];
}

/// Encodes for the query but keeps `{{vars}}` readable.
String _encode(String s) {
  final buf = StringBuffer();
  var i = 0;
  for (final m in RegExp(r'\{\{[^{}]*\}\}').allMatches(s)) {
    buf
      ..write(Uri.encodeQueryComponent(s.substring(i, m.start)))
      ..write(m.group(0));
    i = m.end;
  }
  buf.write(Uri.encodeQueryComponent(s.substring(i)));
  return buf.toString().replaceAll('%2C', ',').replaceAll('%3A', ':').replaceAll('%2F', '/');
}

/// Rows → URL. Disabled rows are kept in the editor but left out of the URL.
String urlWithParams(String url, List<KeyValue> params) {
  final parts = splitUrl(url);
  final query = [
    for (final p in params)
      if (p.enabled && (p.key.isNotEmpty || p.value.isNotEmpty))
        p.value.isEmpty && p.key.isNotEmpty ? _encode(p.key) : '${_encode(p.key)}=${_encode(p.value)}',
  ].join('&');
  return '${parts.base}${query.isEmpty ? '' : '?$query'}${parts.fragment}';
}

/// Merges freshly parsed URL params with the existing rows so disabled rows
/// (which are not in the URL) survive a URL edit.
List<KeyValue> mergeParams(List<KeyValue> fromUrl, List<KeyValue> existing) {
  final disabled = existing.where((p) => !p.enabled).toList();
  return [...fromUrl, ...disabled];
}
