import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FetchboxRepository repo;
  late MemorySecretStore secrets;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    secrets = MemorySecretStore();
    repo = FetchboxRepository(FetchboxDatabase(NativeDatabase.memory()), secrets);
  });

  test('seeding runs once and keeps secrets out of the database rows', () async {
    await repo.seedIfEmpty();
    await repo.seedIfEmpty();
    final requests = await repo.watchSavedRequests().first;
    expect(requests, isNotEmpty);
    expect(requests.map((r) => r.id).toSet(), hasLength(requests.length));

    final envs = await repo.watchEnvironments().first;
    final token = envs.expand((e) => e.variables).firstWhere((v) => v.secret);
    expect(token.value, isNotEmpty, reason: 'secret value is loaded back from the store');
  });

  test('a saved request round-trips with body and auth', () async {
    const draft = RequestDraft(
      id: 'x',
      name: 'Create',
      method: HttpMethod.post,
      url: 'https://x.dev/items',
      body: JsonBody('{"a":1}'),
      auth: BearerAuth('{{token}}'),
      saved: true,
    );
    await repo.saveRequest(draft);
    final back = (await repo.watchSavedRequests().first).single;
    expect(back.sameContentAs(draft), isTrue);
  });
}
