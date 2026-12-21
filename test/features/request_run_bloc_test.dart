import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:fetchbox/features/builder/request_run_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  const resolver = VariableResolver([
    {'baseUrl': 'https://example.com'},
  ]);
  const draft = RequestDraft(id: 'r1', url: '{{baseUrl}}/items');

  late FetchboxRepository repo;
  late FakeExecutor executor;

  setUp(() {
    repo = memoryRepository();
    executor = FakeExecutor();
  });

  blocTest<RequestRunBloc, RunState>(
    'a successful send emits Sending then Success and writes history',
    build: () => RequestRunBloc(repo, executor),
    act: (b) => b.add(const RunSendRequested(draft, resolver)),
    expect: () => [isA<RunSending>(), isA<RunSuccess>()],
    verify: (_) async {
      final history = await repo.watchHistory().first;
      expect(history, hasLength(1));
      expect(history.single.response?.statusCode, 200);
    },
  );

  blocTest<RequestRunBloc, RunState>(
    'a double tap on Send fires one request',
    build: () => RequestRunBloc(repo, executor),
    act: (b) async {
      executor.gate = Completer<void>();
      b
        ..add(const RunSendRequested(draft, resolver))
        ..add(const RunSendRequested(draft, resolver));
      await Future<void>.delayed(Duration.zero);
      executor.gate!.complete();
    },
    expect: () => [isA<RunSending>(), isA<RunSuccess>()],
    verify: (_) => expect(executor.calls, 1),
  );

  blocTest<RequestRunBloc, RunState>(
    'cancel ends in a cancelled failure and leaves history empty',
    build: () => RequestRunBloc(repo, executor),
    act: (b) async {
      executor.gate = Completer<void>();
      b.add(const RunSendRequested(draft, resolver));
      await Future<void>.delayed(Duration.zero);
      b.add(const RunCancelRequested());
    },
    expect: () => [isA<RunSending>(), isA<RunFailure>().having((f) => f.cancelled, 'cancelled', true)],
    verify: (_) async => expect(await repo.watchHistory().first, isEmpty),
  );

  blocTest<RequestRunBloc, RunState>(
    'an undefined variable fails before any network call',
    build: () => RequestRunBloc(repo, executor),
    act: (b) => b.add(const RunSendRequested(RequestDraft(id: 'r2', url: '{{missing}}/x'), resolver)),
    expect: () => [isA<RunFailure>().having((f) => f.message, 'message', contains('missing'))],
    verify: (_) => expect(executor.calls, 0),
  );

  blocTest<RequestRunBloc, RunState>(
    'a network failure is recorded in history',
    build: () => RequestRunBloc(repo, executor..failWith = const SendFailure('Could not reach example.com')),
    act: (b) => b.add(const RunSendRequested(draft, resolver)),
    expect: () => [isA<RunSending>(), isA<RunFailure>()],
    verify: (_) async {
      final history = await repo.watchHistory().first;
      expect(history.single.error, 'Could not reach example.com');
    },
  );
}
