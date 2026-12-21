import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:core_model/core_model.dart';
import 'package:data/src/database.dart';
import 'package:data/src/secret_store.dart';
import 'package:drift/drift.dart' hide Variable;

/// Short, sortable, collision-resistant ids.
String newId() {
  final r = Random.secure();
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final rand = List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join();
  return '$ts$rand';
}

/// Everything the app persists. Streams come straight from drift so lists
/// update themselves after any write.
class FetchboxRepository {
  FetchboxRepository(this._db, this._secrets);

  final FetchboxDatabase _db;
  final SecretStore _secrets;

  static const historyCap = 500;

  // ---------------------------------------------------------------- requests

  Stream<List<RequestDraft>> watchSavedRequests() {
    final q = _db.select(_db.requests)
      ..orderBy([(r) => OrderingTerm.asc(r.sortOrder), (r) => OrderingTerm.desc(r.updatedAt)]);
    return q.watch().map((rows) => rows.map(_toDraft).toList());
  }

  Future<RequestDraft?> getRequest(String id) async {
    final row = await (_db.select(_db.requests)..where((r) => r.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toDraft(row);
  }

  Future<void> saveRequest(RequestDraft d) async {
    final now = DateTime.now();
    await _db
        .into(_db.requests)
        .insertOnConflictUpdate(
          RequestsCompanion.insert(
            id: d.id,
            name: d.name,
            method: d.method.label,
            url: d.url,
            payload: jsonEncode(d.copyWith(saved: true).toJson()),
            collectionId: Value(d.collectionId),
            folderId: Value(d.folderId),
            pinned: Value(d.pinned),
            sortOrder: Value(d.sortOrder),
            updatedAt: now,
          ),
        );
  }

  Future<void> deleteRequest(String id) => (_db.delete(_db.requests)..where((r) => r.id.equals(id))).go();

  Future<RequestDraft> duplicateRequest(RequestDraft d) async {
    final copy = d.copyWith(id: newId(), name: '${d.displayName} copy', pinned: false);
    await saveRequest(copy);
    return copy;
  }

  Future<void> setPinned(String id, {required bool pinned}) async {
    final d = await getRequest(id);
    if (d != null) await saveRequest(d.copyWith(pinned: pinned));
  }

  RequestDraft _toDraft(RequestRow row) {
    final d = RequestDraft.fromJson((jsonDecode(row.payload) as Map).cast<String, Object?>());
    return d.copyWith(
      pinned: row.pinned,
      saved: true,
      collectionId: () => row.collectionId,
      folderId: () => row.folderId,
      sortOrder: row.sortOrder,
      updatedAt: row.updatedAt,
    );
  }

  // ------------------------------------------------------------ collections

  Stream<List<Collection>> watchCollections() {
    final q = _db.select(_db.collections)
      ..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.name)]);
    return q.watch().map((rows) => [for (final r in rows) Collection(id: r.id, name: r.name, sortOrder: r.sortOrder)]);
  }

  Stream<List<Folder>> watchFolders() {
    final q = _db.select(_db.folders)..orderBy([(c) => OrderingTerm.asc(c.sortOrder), (c) => OrderingTerm.asc(c.name)]);
    return q.watch().map(
      (rows) => [
        for (final r in rows) Folder(id: r.id, collectionId: r.collectionId, name: r.name, sortOrder: r.sortOrder),
      ],
    );
  }

  Future<Collection> createCollection(String name) async {
    final c = Collection(id: newId(), name: name);
    await _db.into(_db.collections).insert(CollectionsCompanion.insert(id: c.id, name: name));
    return c;
  }

  Future<void> renameCollection(String id, String name) =>
      (_db.update(_db.collections)..where((c) => c.id.equals(id))).write(CollectionsCompanion(name: Value(name)));

  Future<void> deleteCollection(String id) => _db.transaction(() async {
    await (_db.delete(_db.requests)..where((r) => r.collectionId.equals(id))).go();
    await (_db.delete(_db.collections)..where((c) => c.id.equals(id))).go();
  });

  Future<Folder> createFolder(String collectionId, String name) async {
    final f = Folder(id: newId(), collectionId: collectionId, name: name);
    await _db.into(_db.folders).insert(FoldersCompanion.insert(id: f.id, collectionId: collectionId, name: name));
    return f;
  }

  Future<void> deleteFolder(String id) => _db.transaction(() async {
    await (_db.delete(_db.requests)..where((r) => r.folderId.equals(id))).go();
    await (_db.delete(_db.folders)..where((f) => f.id.equals(id))).go();
  });

  // ---------------------------------------------------------------- history

  Stream<List<HistoryEntry>> watchHistory({int limit = historyCap}) {
    final q =
        _db.select(_db.historyEntries)
          ..orderBy([(h) => OrderingTerm.desc(h.sentAt)])
          ..limit(limit);
    return q.watch().map((rows) => rows.map(_toHistory).toList());
  }

  Future<HistoryEntry?> latestHistoryFor(String requestId) async {
    final q =
        _db.select(_db.historyEntries)
          ..where((h) => h.requestId.equals(requestId))
          ..orderBy([(h) => OrderingTerm.desc(h.sentAt)])
          ..limit(1);
    final row = await q.getSingleOrNull();
    return row == null ? null : _toHistory(row);
  }

  Future<void> addHistory(HistoryEntry e) async {
    final r = e.response;
    await _db
        .into(_db.historyEntries)
        .insert(
          HistoryEntriesCompanion.insert(
            id: e.id,
            requestId: Value(e.request.saved ? e.request.id : null),
            sentAt: e.sentAt,
            method: e.request.method.label,
            url: e.request.url,
            requestJson: jsonEncode(e.request.toJson()),
            status: Value(r?.statusCode),
            durationMs: Value(r?.totalMs),
            sizeBytes: Value(r?.sizeBytes),
            bodyPath: Value(r?.bodyPath),
            responseJson: Value(r == null ? null : jsonEncode(r.toJson())),
            error: Value(e.error),
          ),
        );
    unawaited(_prune());
  }

  Future<void> deleteHistory(String id) async {
    final row = await (_db.select(_db.historyEntries)..where((h) => h.id.equals(id))).getSingleOrNull();
    await (_db.delete(_db.historyEntries)..where((h) => h.id.equals(id))).go();
    if (row?.bodyPath != null) await _deleteBodyIfUnused(row!.bodyPath!);
  }

  Future<void> clearHistory() async {
    final paths =
        await (_db.selectOnly(_db.historyEntries)
          ..addColumns([_db.historyEntries.bodyPath])).map((r) => r.read(_db.historyEntries.bodyPath)).get();
    await _db.delete(_db.historyEntries).go();
    for (final p in paths.nonNulls.toSet()) {
      await _deleteFile(p);
    }
  }

  /// Keeps the newest [historyCap] entries and removes orphaned body files.
  Future<void> _prune() async {
    final old =
        await (_db.select(_db.historyEntries)
              ..orderBy([(h) => OrderingTerm.desc(h.sentAt)])
              ..limit(1000, offset: historyCap))
            .get();
    if (old.isEmpty) return;
    await (_db.delete(_db.historyEntries)..where((h) => h.id.isIn(old.map((e) => e.id)))).go();
    for (final p in old.map((e) => e.bodyPath).nonNulls.toSet()) {
      await _deleteBodyIfUnused(p);
    }
  }

  Future<void> _deleteBodyIfUnused(String path) async {
    final still = await (_db.select(_db.historyEntries)..where((h) => h.bodyPath.equals(path))).get();
    if (still.isEmpty) await _deleteFile(path);
  }

  Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // already gone
    }
  }

  HistoryEntry _toHistory(HistoryRow row) => HistoryEntry(
    id: row.id,
    request: RequestDraft.fromJson((jsonDecode(row.requestJson) as Map).cast<String, Object?>()),
    sentAt: row.sentAt,
    response:
        row.responseJson == null
            ? null
            : ResponseRecord.fromJson((jsonDecode(row.responseJson!) as Map).cast<String, Object?>()),
    error: row.error,
  );

  // ----------------------------------------------------------- environments

  Stream<List<Environment>> watchEnvironments() {
    final envs =
        (_db.select(_db.environments)
          ..orderBy([(e) => OrderingTerm.desc(e.isGlobal), (e) => OrderingTerm.asc(e.sortOrder)])).watch();
    final vars = (_db.select(_db.variables)..orderBy([(v) => OrderingTerm.asc(v.sortOrder)])).watch();

    // Combine both tables; reload whenever either changes.
    late StreamController<List<Environment>> controller;
    StreamSubscription<List<EnvironmentRow>>? s1;
    StreamSubscription<List<VariableRow>>? s2;
    List<EnvironmentRow>? lastEnvs;
    List<VariableRow>? lastVars;

    Future<void> emit() async {
      final e = lastEnvs;
      final v = lastVars;
      if (e == null || v == null) return;
      final secretIds = [
        for (final r in v)
          if (r.secret) r.id,
      ];
      final secrets = await _secrets.readAll(secretIds);
      controller.add([
        for (final env in e)
          Environment(
            id: env.id,
            name: env.name,
            isGlobal: env.isGlobal,
            sortOrder: env.sortOrder,
            variables: [
              for (final r in v)
                if (r.environmentId == env.id)
                  Variable(
                    id: r.id,
                    key: r.key,
                    value: r.secret ? (secrets[r.id] ?? '') : r.value,
                    secret: r.secret,
                    enabled: r.enabled,
                  ),
            ],
          ),
      ]);
    }

    controller = StreamController<List<Environment>>(
      onListen: () {
        s1 = envs.listen((e) {
          lastEnvs = e;
          emit();
        });
        s2 = vars.listen((v) {
          lastVars = v;
          emit();
        });
      },
      onCancel: () async {
        await s1?.cancel();
        await s2?.cancel();
      },
    );
    return controller.stream;
  }

  Future<Environment> createEnvironment(String name) async {
    final count = await _db.select(_db.environments).get();
    final env = Environment(id: newId(), name: name, sortOrder: count.length);
    await _db
        .into(_db.environments)
        .insert(EnvironmentsCompanion.insert(id: env.id, name: name, sortOrder: Value(env.sortOrder)));
    return env;
  }

  Future<void> renameEnvironment(String id, String name) =>
      (_db.update(_db.environments)..where((e) => e.id.equals(id))).write(EnvironmentsCompanion(name: Value(name)));

  Future<void> deleteEnvironment(String id) async {
    final vars = await (_db.select(_db.variables)..where((v) => v.environmentId.equals(id))).get();
    await _db.transaction(() async {
      await (_db.delete(_db.variables)..where((v) => v.environmentId.equals(id))).go();
      await (_db.delete(_db.environments)..where((e) => e.id.equals(id))).go();
    });
    for (final v in vars.where((v) => v.secret)) {
      await _secrets.delete(v.id);
    }
  }

  Future<void> upsertVariable(String environmentId, Variable v, {int sortOrder = 0}) async {
    if (v.secret) {
      await _secrets.write(v.id, v.value);
    } else {
      // Only touch the Keychain/Keystore when the variable used to be secret.
      final was = await (_db.select(_db.variables)..where((r) => r.id.equals(v.id))).getSingleOrNull();
      if (was?.secret ?? false) await _secrets.delete(v.id);
    }
    await _db
        .into(_db.variables)
        .insertOnConflictUpdate(
          VariablesCompanion.insert(
            id: v.id,
            environmentId: environmentId,
            key: v.key,
            value: v.secret ? '' : v.value,
            secret: Value(v.secret),
            enabled: Value(v.enabled),
            sortOrder: Value(sortOrder),
          ),
        );
  }

  Future<void> deleteVariable(String id) async {
    await (_db.delete(_db.variables)..where((v) => v.id.equals(id))).go();
    await _secrets.delete(id);
  }

  // ------------------------------------------------------------------- seed

  /// First launch: a Globals scope, one example environment and a small
  /// collection, so the app is never empty on first open.
  Future<void> seedIfEmpty() async {
    final existing = await _db.select(_db.environments).get();
    if (existing.isNotEmpty) return;

    await _db
        .into(_db.environments)
        .insert(EnvironmentsCompanion.insert(id: 'globals', name: 'Globals', isGlobal: const Value(true)));
    final demo = await createEnvironment('JSONPlaceholder');
    await upsertVariable(demo.id, Variable(id: newId(), key: 'baseUrl', value: 'https://jsonplaceholder.typicode.com'));
    await upsertVariable(demo.id, Variable(id: newId(), key: 'userId', value: '1'), sortOrder: 1);
    final httpbin = await createEnvironment('httpbin');
    await upsertVariable(httpbin.id, Variable(id: newId(), key: 'baseUrl', value: 'https://httpbin.org'));
    await upsertVariable(
      httpbin.id,
      Variable(id: newId(), key: 'token', value: 'demo-secret-token', secret: true),
      sortOrder: 1,
    );

    final c = await createCollection('Getting started');
    final reads = await createFolder(c.id, 'Read');
    final writes = await createFolder(c.id, 'Write');

    final samples = <RequestDraft>[
      RequestDraft(
        id: newId(),
        name: 'Single todo',
        url: '{{baseUrl}}/todos/1',
        collectionId: c.id,
        folderId: reads.id,
        pinned: true,
      ),
      RequestDraft(
        id: newId(),
        name: 'Posts by user',
        url: '{{baseUrl}}/posts?userId={{userId}}',
        params: const [KeyValue(key: 'userId', value: '{{userId}}')],
        collectionId: c.id,
        folderId: reads.id,
      ),
      RequestDraft(
        id: newId(),
        name: 'Large response · 5,000 photos',
        url: '{{baseUrl}}/photos',
        collectionId: c.id,
        folderId: reads.id,
        pinned: true,
      ),
      RequestDraft(
        id: newId(),
        name: 'Create post',
        method: HttpMethod.post,
        url: '{{baseUrl}}/posts',
        body: const JsonBody(
          '{\n  "title": "Hello from Fetchbox",\n  "body": "Light, offline, no account.",\n  "userId": {{userId}}\n}',
        ),
        collectionId: c.id,
        folderId: writes.id,
      ),
      RequestDraft(
        id: newId(),
        name: 'Update post',
        method: HttpMethod.put,
        url: '{{baseUrl}}/posts/1',
        body: const JsonBody('{\n  "id": 1,\n  "title": "Updated"\n}'),
        collectionId: c.id,
        folderId: writes.id,
      ),
      RequestDraft(
        id: newId(),
        name: 'Delete post',
        method: HttpMethod.delete,
        url: '{{baseUrl}}/posts/1',
        collectionId: c.id,
        folderId: writes.id,
      ),
      RequestDraft(
        id: newId(),
        name: 'Echo headers',
        url: 'https://httpbin.org/anything',
        headers: const [KeyValue(key: 'X-Client', value: 'Fetchbox')],
        auth: const BearerAuth('{{token}}'),
        collectionId: c.id,
      ),
    ];
    for (final (i, s) in samples.indexed) {
      await saveRequest(s.copyWith(sortOrder: i));
    }
  }
}
