import 'package:core_model/core_model.dart';
import 'package:fetchbox/features/builder/request_editor_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  RequestEditorCubit editor([RequestDraft? d]) =>
      RequestEditorCubit(memoryRepository(), d ?? const RequestDraft(id: 'r1'), persistOnEdit: false);

  test('typing a query string fills the params table', () async {
    final c = editor()..setUrl('{{baseUrl}}/photos?albumId=3&limit=10');
    expect(c.state.draft.params.map((p) => (p.key, p.value)), [('albumId', '3'), ('limit', '10')]);
    await c.close();
  });

  test('unchecking a param drops it from the URL but keeps the row', () async {
    final c = editor()..setUrl('https://x.dev/a?albumId=3');
    final p = c.state.draft.params.single;
    c.setParams([p.copyWith(enabled: false)]);
    expect(c.state.draft.url, 'https://x.dev/a');
    expect(c.state.draft.params.single.enabled, isFalse);
    await c.close();
  });

  test('format leaves invalid JSON alone and pretty-prints valid JSON', () async {
    final c = editor()..setBody(const JsonBody('{"a":1'));
    expect(c.formatJson(), isFalse);
    c.setBody(const JsonBody('{"a":[1,2]}'));
    expect(c.formatJson(), isTrue);
    expect((c.state.draft.body as JsonBody).text, contains('\n'));
    await c.close();
  });
}
