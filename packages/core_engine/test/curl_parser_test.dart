import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:test/test.dart';

CurlParseResult p(String s) => const CurlParser().parse(s, id: 't');

void main() {
  group('real copy-pasted commands', () {
    test('Chrome "Copy as cURL (bash)"', () {
      final r = p(r"""
curl 'https://api.example.com/v1/users?page=2&limit=10' \
  -H 'accept: application/json' \
  -H 'authorization: Bearer abc.def' \
  -H 'user-agent: Mozilla/5.0' \
  --compressed""");
      expect(r.request.method, HttpMethod.get);
      expect(r.request.params.map((e) => e.key), ['page', 'limit']);
      expect(r.request.auth, const BearerAuth('abc.def'));
      expect(r.request.headers.length, 2);
      expect(r.warnings, isEmpty);
    });

    test('POST JSON with -d implies POST and JSON body', () {
      final r = p(
        '''curl -X POST https://x.io/items -H "Content-Type: application/json" -d '{"name":"pen","qty":2}' ''',
      );
      expect(r.request.method, HttpMethod.post);
      expect(r.request.body, isA<JsonBody>());
      expect((r.request.body as JsonBody).text, contains('"qty": 2'));
      expect(r.request.headers, isEmpty);
    });

    test('--json flag', () {
      final r = p("curl --json '{\"a\":1}' https://x.io");
      expect(r.request.method, HttpMethod.post);
      expect(r.request.body, isA<JsonBody>());
    });

    test('form urlencoded from -d pairs', () {
      final r = p('curl https://x.io/login -d user=ada -d "pass=s3cr%21t"');
      final body = r.request.body as UrlEncodedBody;
      expect(body.fields.map((f) => f.value), ['ada', 's3cr!t']);
    });

    test('bundled and attached short flags', () {
      final r = p("curl -sSLk -XPUT -H'X-A: 1' https://x.io -m 5");
      expect(r.request.method, HttpMethod.put);
      expect(r.request.headers.single.key, 'X-A');
      expect(r.request.settings.trustSelfSigned, isTrue);
      expect(r.request.settings.timeoutMs, 5000);
    });

    test('basic auth, multipart, -G', () {
      expect(p('curl -u ada:pw https://x.io').request.auth, const BasicAuth('ada', 'pw'));
      final f = p('curl -F name=ada -F avatar=@me.png https://x.io/up');
      expect(f.request.body, isA<FormDataBody>());
      expect(f.warnings.single, contains('me.png'));
      final g = p('curl -G https://x.io/s -d q=dart -d n=5');
      expect(g.request.url, 'https://x.io/s?q=dart&n=5');
      expect(g.request.method, HttpMethod.get);
    });

    test(r"ANSI-C $'…' quoting", () {
      final r = p(r'''curl https://x.io -H $'X-Line: a\tb' --data-raw $'{"a":\'b\'}' ''');
      expect(r.request.headers.single.value, 'a\tb');
    });

    test('Windows cmd caret escapes', () {
      final r = p('curl ^"https://x.io/a?b=1^" ^\n  -H ^"accept: */*^"');
      expect(r.request.url, 'https://x.io/a?b=1');
      expect(r.request.headers.single.value, '*/*');
    });

    test('unknown options become warnings, not failures', () {
      final r = p('curl --weird-flag https://x.io');
      expect(r.warnings.single, contains('--weird-flag'));
    });

    test('no URL throws', () {
      expect(() => p('curl -H "a: b"'), throwsA(isA<CurlParseException>()));
    });

    test('looksLikeCurl', () {
      expect(looksLikeCurl(r'$ curl https://x'), isTrue);
      expect(looksLikeCurl('curly braces'), isFalse);
    });
  });

  group('writer', () {
    test('round-trips through the parser', () {
      const draft = RequestDraft(
        id: 'a',
        method: HttpMethod.patch,
        url: "https://x.io/u/{{id}}?q=it's",
        headers: [KeyValue(key: 'X-Key', value: '{{token}}')],
        body: JsonBody('{"a": 1}'),
      );
      final text = toCurl(draft, lookup: {'id': '7', 'token': 'shh'}.get, secretKeys: {'token'});
      expect(text, contains('{{token}}'));
      expect(text, isNot(contains('shh')));
      final back = p(text).request;
      expect(back.method, HttpMethod.patch);
      expect(back.url, "https://x.io/u/7?q=it's");
      expect(back.body, isA<JsonBody>());
    });
  });

  group('resolver', () {
    test('first scope wins, missing are reported', () {
      const r = VariableResolver([
        {'host': 'local'},
        {'host': 'prod', 'v': '2'},
      ]);
      const d = RequestDraft(id: 'x', url: 'https://{{host}}/v{{v}}/{{missing}}');
      final res = r.resolve(d);
      expect(res, isA<Unresolvable>());
      expect((res as Unresolvable).missingVariables, {'missing'});
      final ok = r.resolve(d.copyWith(url: 'https://{{host}}/v{{ v }}'));
      expect((ok as Resolved).request.uri.toString(), 'https://local/v2');
    });

    test('json body validation tolerates variables', () {
      expect(validateJsonBody('{"id": {{id}}}'), isNull);
      expect(validateJsonBody('{"id": }'), isNotNull);
    });
  });

  group('query sync', () {
    test('params <-> url keeps vars readable', () {
      final url = urlWithParams('https://x.io/a?old=1#top', const [
        KeyValue(key: 'q', value: 'a b'),
        KeyValue(key: 'tok', value: '{{t}}'),
        KeyValue(key: 'off', value: '1', enabled: false),
      ]);
      expect(url, 'https://x.io/a?q=a+b&tok={{t}}#top');
      expect(parseQueryParams(url).map((e) => e.value), ['a b', '{{t}}']);
    });
  });
}

extension on Map<String, String> {
  String? get(String k) => this[k];
}
