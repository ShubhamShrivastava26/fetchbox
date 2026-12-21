import 'dart:async';
import 'dart:io';

import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';

FetchboxRepository memoryRepository() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return FetchboxRepository(FetchboxDatabase(NativeDatabase.memory()), MemorySecretStore());
}

ResponseRecord okResponse({int status = 200}) => ResponseRecord(
  statusCode: status,
  reasonPhrase: 'OK',
  headers: const [('content-type', 'application/json')],
  bodyPath: '/dev/null',
  sizeBytes: 2,
  totalMs: 12,
  ttfbMs: 8,
  finalUrl: 'https://example.com/',
  receivedAt: DateTime(2026),
);

/// An executor that never touches the network. Each send waits for
/// [gate] (when set) so tests can cancel or double-tap mid-flight.
class FakeExecutor extends Executor {
  FakeExecutor() : super(bodiesDir: Directory.systemTemp);

  int calls = 0;
  Completer<void>? gate;
  SendFailure? failWith;

  @override
  Future<ResponseRecord> send(ResolvedRequest r, {CancelToken? cancelToken, ReceiveProgress? onProgress}) async {
    calls++;
    final g = gate;
    if (g != null) {
      await Future.any([g.future, if (cancelToken != null) cancelToken.whenCancel]);
      if (cancelToken?.isCancelled ?? false) {
        throw const SendFailure('Cancelled', cancelled: true);
      }
    }
    final f = failWith;
    if (f != null) throw f;
    return okResponse();
  }
}
