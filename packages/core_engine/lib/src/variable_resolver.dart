import 'dart:convert';

import 'package:core_engine/src/query_sync.dart';
import 'package:core_engine/src/variables.dart';
import 'package:core_model/core_model.dart';

/// A request with every variable substituted and auth folded into headers.
/// What the executor sends.
final class ResolvedRequest {
  const ResolvedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
    required this.settings,
  });

  final HttpMethod method;
  final Uri uri;
  final List<(String, String)> headers;
  final RequestBody body;
  final RequestSettings settings;
}

/// Outcome of resolving: either a sendable request, or the reasons it can't
/// be sent yet. Sealed so the caller must handle both.
sealed class ResolveResult {
  const ResolveResult();
}

final class Resolved extends ResolveResult {
  const Resolved(this.request);
  final ResolvedRequest request;
}

final class Unresolvable extends ResolveResult {
  const Unresolvable({this.missingVariables = const {}, this.urlError});
  final Set<String> missingVariables;
  final String? urlError;

  String get message {
    if (missingVariables.isNotEmpty) {
      final names = missingVariables.map((n) => '{{$n}}').join(', ');
      return 'Unresolved ${missingVariables.length == 1 ? 'variable' : 'variables'}: $names';
    }
    return urlError ?? 'Invalid request';
  }
}

/// Resolves `{{variables}}` through ordered scopes: the first scope that
/// defines a name wins (request → folder → environment → global).
final class VariableResolver {
  const VariableResolver(this.scopes);

  final List<Map<String, String>> scopes;

  String? lookup(String name) {
    for (final scope in scopes) {
      final v = scope[name];
      if (v != null) return v;
    }
    return null;
  }

  bool isDefined(String name) => lookup(name) != null;

  /// Names used anywhere in [draft] that no scope defines.
  Set<String> unresolvedIn(RequestDraft draft) {
    final missing = <String>{};
    void scan(String s) {
      for (final v in findVariables(s)) {
        if (!isDefined(v.name)) missing.add(v.name);
      }
    }

    scan(draft.url);
    for (final h in draft.headers.where((h) => h.enabled)) {
      scan(h.key);
      scan(h.value);
    }
    switch (draft.body) {
      case JsonBody(:final text) || RawBody(:final text):
        scan(text);
      case UrlEncodedBody(:final fields) || FormDataBody(:final fields):
        for (final f in fields.where((f) => f.enabled)) {
          scan(f.key);
          scan(f.value);
        }
      case NoBody():
        break;
    }
    switch (draft.auth) {
      case BearerAuth(:final token):
        scan(token);
      case BasicAuth(:final username, :final password):
        scan(username);
        scan(password);
      case ApiKeyAuth(:final header, :final value):
        scan(header);
        scan(value);
      case NoAuth():
        break;
    }
    return missing;
  }

  ResolveResult resolve(RequestDraft draft) {
    final missing = unresolvedIn(draft);
    if (missing.isNotEmpty) return Unresolvable(missingVariables: missing);

    String sub(String s) => substitute(s, lookup);

    var url = sub(draft.url.trim());
    if (url.isEmpty) return const Unresolvable(urlError: 'Enter a URL');
    if (!url.contains('://')) url = 'https://$url';
    final Uri uri;
    try {
      uri = Uri.parse(url);
    } on FormatException catch (e) {
      return Unresolvable(urlError: 'Invalid URL: ${e.message}');
    }
    if (!uri.hasAuthority || uri.host.isEmpty) {
      return const Unresolvable(urlError: 'URL needs a host');
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return Unresolvable(urlError: 'Unsupported scheme "${uri.scheme}"');
    }

    final headers = <(String, String)>[
      for (final h in draft.headers)
        if (h.enabled && h.key.trim().isNotEmpty) (sub(h.key.trim()), sub(h.value)),
    ];
    bool hasHeader(String name) => headers.any((h) => h.$1.toLowerCase() == name.toLowerCase());

    switch (draft.auth) {
      case BearerAuth(:final token) when token.isNotEmpty && !hasHeader('authorization'):
        headers.add(('Authorization', 'Bearer ${sub(token)}'));
      case BasicAuth(:final username, :final password) when !hasHeader('authorization'):
        final raw = base64.encode(utf8.encode('${sub(username)}:${sub(password)}'));
        headers.add(('Authorization', 'Basic $raw'));
      case ApiKeyAuth(:final header, :final value) when header.isNotEmpty:
        headers.add((sub(header), sub(value)));
      default:
        break;
    }

    final body = switch (draft.body) {
      JsonBody(:final text) => JsonBody(sub(text)),
      RawBody(:final text, :final contentType) => RawBody(sub(text), contentType: contentType),
      UrlEncodedBody(:final fields) => UrlEncodedBody([
        for (final f in fields)
          if (f.enabled && f.key.isNotEmpty) f.copyWith(key: sub(f.key), value: sub(f.value)),
      ]),
      FormDataBody(:final fields) => FormDataBody([
        for (final f in fields)
          if (f.enabled && f.key.isNotEmpty) f.copyWith(key: sub(f.key), value: sub(f.value)),
      ]),
      NoBody() => const NoBody(),
    };

    final ct = body.impliedContentType;
    if (ct != null && !hasHeader('content-type')) headers.add(('Content-Type', ct));

    return Resolved(
      ResolvedRequest(method: draft.method, uri: uri, headers: headers, body: body, settings: draft.settings),
    );
  }
}

/// Validates a JSON body; returns a short message or null when valid.
/// Variables are replaced with a placeholder first so `{"id": {{id}}}` passes.
String? validateJsonBody(String text) {
  if (text.trim().isEmpty) return null;
  final probe = text.replaceAll(variablePattern, '0');
  try {
    jsonDecode(probe);
    return null;
  } on FormatException catch (e) {
    final msg = e.message;
    final offset = e.offset;
    if (offset is int && offset <= probe.length) {
      final before = probe.substring(0, offset);
      final line = '\n'.allMatches(before).length + 1;
      final col = offset - (before.lastIndexOf('\n') + 1) + 1;
      return '$msg (line $line, col $col)';
    }
    return msg;
  }
}

/// Re-exported for convenience so features only import core_engine.
List<KeyValue> paramsOf(String url) => parseQueryParams(url);
