import 'dart:convert';

import 'package:core_engine/src/query_sync.dart';
import 'package:core_model/core_model.dart';

/// The result of importing a cURL command: the request plus anything that
/// was skipped, so the import sheet can flag it.
final class CurlParseResult {
  const CurlParseResult(this.request, this.warnings);
  final RequestDraft request;
  final List<String> warnings;
}

/// Thrown when the text cannot be read as a command at all.
final class CurlParseException implements Exception {
  const CurlParseException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// True when [text] looks like a cURL command (for the clipboard prompt).
bool looksLikeCurl(String? text) {
  if (text == null) return false;
  final t = text.trimLeft().replaceFirst(RegExp(r'^\$\s*'), '');
  return RegExp(r'^curl(\.exe)?\s', caseSensitive: false).hasMatch(t);
}

/// Parses real-world copy-pasted cURL commands: bash quoting (`'…'`, `"…"`,
/// `$'…'`), line continuations (`\` and Windows `^`), joined short flags
/// (`-sSL`, `-XPOST`) and `--long=value` forms.
final class CurlParser {
  const CurlParser();

  static const _noValueFlags = {
    '-s',
    '--silent',
    '-S',
    '--show-error',
    '-v',
    '--verbose',
    '-i',
    '--include',
    '--compressed',
    '-N',
    '--no-buffer',
    '--http1.1',
    '--http2',
    '--http2-prior-knowledge',
    '--http3',
    '-f',
    '--fail',
    '--fail-with-body',
    '-#',
    '--progress-bar',
    '-g',
    '--globoff',
    '-O',
    '--remote-name',
    '-J',
    '--remote-header-name',
    '--location-trusted',
    '-n',
    '--netrc',
    '--tr-encoding',
    '--no-keepalive',
    '-q',
    '--disable',
    '-0',
    '--http1.0',
    '--ssl',
    '--ssl-reqd',
    '-4',
    '--ipv4',
    '-6',
    '--ipv6',
    '--raw',
    '--no-progress-meter',
  };

  static const _ignoredValueFlags = {
    '-o',
    '--output',
    '-x',
    '--proxy',
    '--cert',
    '-E',
    '--key',
    '--cacert',
    '--capath',
    '-w',
    '--write-out',
    '--retry',
    '--retry-delay',
    '--retry-max-time',
    '--resolve',
    '-c',
    '--cookie-jar',
    '--max-redirs',
    '-r',
    '--range',
    '--connect-timeout',
    '-y',
    '--speed-time',
    '-Y',
    '--speed-limit',
    '--limit-rate',
    '--interface',
    '--dns-servers',
    '-U',
    '--proxy-user',
    '--proxy-header',
    '--keepalive-time',
    '--cert-type',
    '--key-type',
    '--pass',
    '--ciphers',
    '-K',
    '--config',
    '--trace',
    '--trace-ascii',
    '--stderr',
    '--unix-socket',
    '--abstract-unix-socket',
    '--expect100-timeout',
    '-z',
    '--time-cond',
    '--create-dirs',
    '--output-dir',
    '-D',
    '--dump-header',
    '--aws-sigv4',
    '--oauth2-bearer',
  };

  CurlParseResult parse(String input, {required String id}) {
    final tokens = tokenize(input);
    if (tokens.isEmpty) throw const CurlParseException('Nothing to import');
    var i = 0;
    if (tokens.first.toLowerCase() == 'curl' || tokens.first.toLowerCase() == 'curl.exe') i = 1;

    final warnings = <String>[];
    String? method;
    String? url;
    final headers = <KeyValue>[];
    final data = <String>[];
    final form = <KeyValue>[];
    Auth auth = const NoAuth();
    var getMode = false;
    var head = false;
    var settings = const RequestSettings();
    var jsonFlag = false;

    String? takeValue(String flag, String? attached) {
      if (attached != null) return attached;
      if (i + 1 < tokens.length) return tokens[++i];
      warnings.add('$flag has no value');
      return null;
    }

    for (; i < tokens.length; i++) {
      var tok = tokens[i];
      String? attached;

      if (tok.startsWith('--')) {
        final eq = tok.indexOf('=');
        if (eq > 0) {
          attached = tok.substring(eq + 1);
          tok = tok.substring(0, eq);
        }
      } else if (tok.startsWith('-') && tok.length > 2) {
        // -XPOST, -H'…', or bundled no-value flags like -sSL.
        final head2 = tok.substring(0, 2);
        if (_takesValue(head2)) {
          attached = tok.substring(2);
          tok = head2;
        } else {
          final letters = tok.substring(1).split('');
          final expanded = <String>[];
          for (var j = 0; j < letters.length; j++) {
            final f = '-${letters[j]}';
            if (_takesValue(f)) {
              expanded.add(f);
              final rest = tok.substring(j + 2);
              if (rest.isNotEmpty) expanded.add(rest);
              break;
            }
            expanded.add(f);
          }
          tokens
            ..removeAt(i)
            ..insertAll(i, expanded);
          i--;
          continue;
        }
      }

      switch (tok) {
        case '-X' || '--request':
          method = takeValue(tok, attached)?.toUpperCase();
        case '-H' || '--header':
          final h = takeValue(tok, attached);
          if (h == null) break;
          final colon = h.indexOf(':');
          if (colon <= 0) {
            // `-H 'X-Empty;'` sends an empty header in curl.
            if (h.endsWith(';')) {
              headers.add(KeyValue(key: h.substring(0, h.length - 1).trim(), value: ''));
            } else {
              warnings.add('Skipped header "$h"');
            }
            break;
          }
          headers.add(KeyValue(key: h.substring(0, colon).trim(), value: h.substring(colon + 1).trim()));
        case '-d' || '--data' || '--data-ascii' || '--data-binary' || '--data-raw':
          final d = takeValue(tok, attached);
          if (d == null) break;
          if (d.startsWith('@') && tok != '--data-raw') {
            warnings.add('Body from file "${d.substring(1)}" was not imported');
          } else {
            data.add(tok == '-d' || tok == '--data' || tok == '--data-ascii' ? d.replaceAll(RegExp(r'[\r\n]'), '') : d);
          }
        case '--data-urlencode':
          final d = takeValue(tok, attached);
          if (d == null) break;
          final eq = d.indexOf('=');
          if (eq < 0) {
            data.add(Uri.encodeQueryComponent(d));
          } else {
            data.add('${d.substring(0, eq)}=${Uri.encodeQueryComponent(d.substring(eq + 1))}');
          }
        case '--json':
          final d = takeValue(tok, attached);
          if (d == null) break;
          data.add(d);
          jsonFlag = true;
        case '-F' || '--form' || '--form-string':
          final f = takeValue(tok, attached);
          if (f == null) break;
          final eq = f.indexOf('=');
          if (eq <= 0) {
            warnings.add('Skipped form field "$f"');
            break;
          }
          final key = f.substring(0, eq);
          var value = f.substring(eq + 1);
          final isFile = tok != '--form-string' && value.startsWith('@');
          if (isFile) {
            value = value.substring(1).split(';').first;
            warnings.add('Form file "$value" needs to be picked again on this phone');
          }
          form.add(KeyValue(key: key, value: value, isFile: isFile));
        case '-u' || '--user':
          final u = takeValue(tok, attached);
          if (u == null) break;
          final colon = u.indexOf(':');
          auth = colon < 0 ? BasicAuth(u, '') : BasicAuth(u.substring(0, colon), u.substring(colon + 1));
        case '-A' || '--user-agent':
          final v = takeValue(tok, attached);
          if (v != null) headers.add(KeyValue(key: 'User-Agent', value: v));
        case '-e' || '--referer':
          final v = takeValue(tok, attached);
          if (v != null) headers.add(KeyValue(key: 'Referer', value: v));
        case '-b' || '--cookie':
          final v = takeValue(tok, attached);
          if (v == null) break;
          if (v.contains('=')) {
            headers.add(KeyValue(key: 'Cookie', value: v));
          } else {
            warnings.add('Cookie file "$v" was not imported');
          }
        case '-G' || '--get':
          getMode = true;
        case '-I' || '--head':
          head = true;
        case '-L' || '--location':
          settings = settings.copyWith(followRedirects: true);
        case '-k' || '--insecure':
          settings = settings.copyWith(trustSelfSigned: true);
        case '-m' || '--max-time':
          final v = takeValue(tok, attached);
          final secs = double.tryParse(v ?? '');
          if (secs != null) settings = settings.copyWith(timeoutMs: (secs * 1000).round());
        case '--url':
          url = takeValue(tok, attached);
        case '-T' || '--upload-file':
          final v = takeValue(tok, attached);
          warnings.add('Upload of "$v" was not imported');
          method ??= 'PUT';
        default:
          if (_noValueFlags.contains(tok)) break;
          if (_ignoredValueFlags.contains(tok)) {
            takeValue(tok, attached);
            break;
          }
          if (tok.startsWith('-') && tok.length > 1) {
            warnings.add('Ignored option $tok');
            break;
          }
          if (url == null) {
            url = tok;
          } else {
            warnings.add('Ignored extra argument "$tok"');
          }
      }
    }

    if (url == null || url.isEmpty) throw const CurlParseException('No URL found in the command');

    if (jsonFlag) {
      if (!headers.any((h) => h.key.toLowerCase() == 'content-type')) {
        headers.add(const KeyValue(key: 'Content-Type', value: 'application/json'));
      }
      if (!headers.any((h) => h.key.toLowerCase() == 'accept')) {
        headers.add(const KeyValue(key: 'Accept', value: 'application/json'));
      }
    }

    var finalUrl = url;
    RequestBody body = const NoBody();
    final joined = jsonFlag ? data.join() : data.join('&');

    if (getMode && data.isNotEmpty) {
      final sep = finalUrl.contains('?') ? '&' : '?';
      finalUrl = '$finalUrl$sep$joined';
    } else if (form.isNotEmpty) {
      body = FormDataBody(form);
      headers.removeWhere(
        (h) => h.key.toLowerCase() == 'content-type' && h.value.toLowerCase().startsWith('multipart/'),
      );
    } else if (data.isNotEmpty) {
      body = _bodyFor(joined, headers);
    }

    // Promote `Authorization: Bearer …` to the Auth tab.
    if (auth is NoAuth) {
      final idx = headers.indexWhere(
        (h) => h.key.toLowerCase() == 'authorization' && h.value.toLowerCase().startsWith('bearer '),
      );
      if (idx >= 0) {
        auth = BearerAuth(headers[idx].value.substring(7).trim());
        headers.removeAt(idx);
      }
    }

    final resolvedMethod =
        method != null
            ? HttpMethod.parse(method)
            : head
            ? HttpMethod.head
            : (body is! NoBody)
            ? HttpMethod.post
            : HttpMethod.get;
    if (method != null && HttpMethod.parse(method).label != method) {
      warnings.add('Unknown method $method, using GET');
    }

    return CurlParseResult(
      RequestDraft(
        id: id,
        method: resolvedMethod,
        url: finalUrl,
        params: parseQueryParams(finalUrl),
        headers: headers,
        body: body,
        auth: auth,
        settings: settings,
      ),
      warnings,
    );
  }

  static RequestBody _bodyFor(String data, List<KeyValue> headers) {
    final ctIndex = headers.indexWhere((h) => h.key.toLowerCase() == 'content-type');
    final ct = ctIndex >= 0 ? headers[ctIndex].value.toLowerCase() : '';
    final trimmed = data.trimLeft();
    final looksJson = trimmed.startsWith('{') || trimmed.startsWith('[');

    if (ct.contains('json') || (ct.isEmpty && looksJson)) {
      if (ct.startsWith('application/json') && ctIndex >= 0) headers.removeAt(ctIndex);
      return JsonBody(_pretty(data));
    }
    if (ct.isEmpty || ct.startsWith('application/x-www-form-urlencoded')) {
      if (ctIndex >= 0) headers.removeAt(ctIndex);
      final fields = <KeyValue>[];
      for (final part in data.split('&')) {
        if (part.isEmpty) continue;
        final eq = part.indexOf('=');
        String dec(String s) {
          try {
            return Uri.decodeQueryComponent(s);
          } on Object {
            return s;
          }
        }

        fields.add(
          eq < 0
              ? KeyValue(key: dec(part), value: '')
              : KeyValue(key: dec(part.substring(0, eq)), value: dec(part.substring(eq + 1))),
        );
      }
      return UrlEncodedBody(fields);
    }
    if (ctIndex >= 0) headers.removeAt(ctIndex);
    return RawBody(data, contentType: ct);
  }

  static String _pretty(String text) {
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(text));
    } on FormatException {
      return text; // may contain {{vars}}; keep as typed
    }
  }

  static bool _takesValue(String flag) => switch (flag) {
    '-X' || '-H' || '-d' || '-F' || '-u' || '-A' || '-e' || '-b' || '-m' || '-T' => true,
    _ => _ignoredValueFlags.contains(flag),
  };

  /// Splits a shell command line into words, honouring bash quoting rules.
  static List<String> tokenize(String input) {
    var text = input.replaceAll('\r\n', '\n');
    // Windows cmd "Copy as cURL": ^ escapes and ^ line continuations.
    if (RegExp(r'\^\n').hasMatch(text) || text.contains('^"')) {
      text = text.replaceAll('^\n', ' ').replaceAllMapped(RegExp(r'\^(.)'), (m) => m.group(1)!);
    }
    text = text.trimLeft().replaceFirst(RegExp(r'^\$\s+'), '');

    final out = <String>[];
    final cur = StringBuffer();
    var inToken = false;
    var i = 0;

    while (i < text.length) {
      final c = text[i];
      if (c == ' ' || c == '\t' || c == '\n') {
        if (inToken) {
          out.add(cur.toString());
          cur.clear();
          inToken = false;
        }
        i++;
        continue;
      }
      if (c == r'\' && i + 1 < text.length && text[i + 1] == '\n') {
        i += 2; // line continuation: not part of any word
        continue;
      }
      inToken = true;
      if (c == r'\') {
        if (i + 1 < text.length) {
          if (text[i + 1] != '\n') cur.write(text[i + 1]);
          i += 2;
        } else {
          i++;
        }
        continue;
      }
      if (c == "'") {
        final end = text.indexOf("'", i + 1);
        if (end < 0) throw const CurlParseException('Unclosed single quote');
        cur.write(text.substring(i + 1, end));
        i = end + 1;
        continue;
      }
      if (c == r'$' && i + 1 < text.length && text[i + 1] == "'") {
        i = _ansiC(text, i + 2, cur);
        continue;
      }
      if (c == '"') {
        i++;
        var closed = false;
        while (i < text.length) {
          final d = text[i];
          if (d == '"') {
            closed = true;
            i++;
            break;
          }
          if (d == r'\' && i + 1 < text.length) {
            final n = text[i + 1];
            if (n == '"' || n == r'\' || n == r'$' || n == '`') {
              cur.write(n);
              i += 2;
              continue;
            }
            if (n == '\n') {
              i += 2;
              continue;
            }
          }
          cur.write(d);
          i++;
        }
        if (!closed) throw const CurlParseException('Unclosed double quote');
        continue;
      }
      cur.write(c);
      i++;
    }
    if (inToken) out.add(cur.toString());
    return out;
  }

  static int _ansiC(String text, int start, StringBuffer cur) {
    var i = start;
    while (i < text.length) {
      final c = text[i];
      if (c == "'") return i + 1;
      if (c == r'\' && i + 1 < text.length) {
        final n = text[i + 1];
        switch (n) {
          case 'n':
            cur.write('\n');
          case 't':
            cur.write('\t');
          case 'r':
            cur.write('\r');
          case "'" || '"' || r'\' || '?':
            cur.write(n);
          case 'x':
            final hex = RegExp('^[0-9a-fA-F]{1,2}').stringMatch(text.substring(i + 2)) ?? '';
            if (hex.isEmpty) {
              cur.write(r'\x');
            } else {
              cur.writeCharCode(int.parse(hex, radix: 16));
              i += hex.length;
            }
          case 'u':
            final hex = RegExp('^[0-9a-fA-F]{1,4}').stringMatch(text.substring(i + 2)) ?? '';
            if (hex.isEmpty) {
              cur.write(r'\u');
            } else {
              cur.writeCharCode(int.parse(hex, radix: 16));
              i += hex.length;
            }
          default:
            cur.write('\\$n');
        }
        i += 2;
        continue;
      }
      cur.write(c);
      i++;
    }
    throw const CurlParseException(r"Unclosed $'…' quote");
  }
}
