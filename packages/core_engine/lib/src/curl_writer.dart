import 'dart:convert';

import 'package:core_engine/src/variables.dart';
import 'package:core_model/core_model.dart';

/// Writes a request back out as a portable bash cURL command.
///
/// Variables are substituted from [lookup] except those named in
/// [secretKeys], which stay as `{{name}}` so a pasted command never leaks
/// a token by default.
String toCurl(
  RequestDraft draft, {
  String? Function(String name)? lookup,
  Set<String> secretKeys = const {},
  bool multiline = true,
}) {
  String sub(String s) => lookup == null ? s : substitute(s, (name) => secretKeys.contains(name) ? null : lookup(name));

  final parts = <String>['curl'];
  final hasBody = draft.body is! NoBody;
  switch (draft.method) {
    case HttpMethod.head:
      parts.add('-I');
    case HttpMethod.get when !hasBody:
    case HttpMethod.post when hasBody:
      break; // implied by curl
    default:
      parts.add('-X ${draft.method.label}');
  }
  parts.add(_q(sub(draft.url.trim())));

  for (final h in draft.headers) {
    if (!h.enabled || h.key.isEmpty) continue;
    parts.add('-H ${_q('${sub(h.key)}: ${sub(h.value)}')}');
  }

  switch (draft.auth) {
    case BearerAuth(:final token) when token.isNotEmpty:
      parts.add('-H ${_q('Authorization: Bearer ${sub(token)}')}');
    case BasicAuth(:final username, :final password):
      parts.add('-u ${_q('${sub(username)}:${sub(password)}')}');
    case ApiKeyAuth(:final header, :final value) when header.isNotEmpty:
      parts.add('-H ${_q('${sub(header)}: ${sub(value)}')}');
    default:
      break;
  }

  bool hasCt() => draft.headers.any((h) => h.enabled && h.key.toLowerCase() == 'content-type');

  switch (draft.body) {
    case JsonBody(:final text) when text.trim().isNotEmpty:
      if (!hasCt()) parts.add("-H 'Content-Type: application/json'");
      parts.add('--data-raw ${_q(_compact(sub(text)))}');
    case RawBody(:final text, :final contentType) when text.isNotEmpty:
      if (!hasCt()) parts.add('-H ${_q('Content-Type: $contentType')}');
      parts.add('--data-raw ${_q(sub(text))}');
    case UrlEncodedBody(:final fields):
      for (final f in fields.where((f) => f.enabled && f.key.isNotEmpty)) {
        parts.add('--data-urlencode ${_q('${sub(f.key)}=${sub(f.value)}')}');
      }
    case FormDataBody(:final fields):
      for (final f in fields.where((f) => f.enabled && f.key.isNotEmpty)) {
        parts.add('-F ${_q('${sub(f.key)}=${f.isFile ? '@' : ''}${sub(f.value)}')}');
      }
    default:
      break;
  }

  if (draft.settings.followRedirects) parts.add('-L');
  if (draft.settings.trustSelfSigned) parts.add('-k');

  return parts.join(multiline ? ' \\\n  ' : ' ');
}

String _compact(String text) {
  try {
    return jsonEncode(jsonDecode(text));
  } on FormatException {
    return text;
  }
}

/// Single-quotes for bash: `it's` → `'it'\''s'`.
String _q(String s) {
  if (s.isNotEmpty && RegExp(r'^[A-Za-z0-9_\-./:@%+=,]+$').hasMatch(s)) return s;
  return "'${s.replaceAll("'", r"'\''")}'";
}
