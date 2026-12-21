import 'dart:async';

import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:fetchbox/design/theme.dart';
import 'package:fetchbox/features/builder/request_run_bloc.dart';
import 'package:fetchbox/features/response/response_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// The sheet can hold a looping indicator, so pump a fixed time instead of
/// waiting for every animation to stop.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  Future<RequestRunBloc> pumpBuilderWithSheet(WidgetTester tester, TargetPlatform platform) async {
    final bloc = RequestRunBloc(memoryRepository(), FakeExecutor());
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light).copyWith(platform: platform),
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder:
                            (_) => BlocProvider.value(
                              value: bloc,
                              child: const Scaffold(
                                body: Stack(fit: StackFit.expand, children: [Text('builder'), ResponseSheet()]),
                              ),
                            ),
                      ),
                    ),
                child: const Text('open'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    // An undefined variable fails straight away, which opens the sheet.
    bloc.add(const RunSendRequested(RequestDraft(id: 'r', url: '{{nope}}/x'), VariableResolver([])));
    await settle(tester);
    expect(bloc.state, isA<RunFailure>());
    return bloc;
  }

  testWidgets('Android back closes the response sheet before leaving the page', (tester) async {
    final bloc = await pumpBuilderWithSheet(tester, TargetPlatform.android);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(bloc.state, isA<RunIdle>());
    expect(find.text('builder'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('builder'), findsNothing);
    unawaited(bloc.close());
    await tester.pump();
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('on iOS back leaves the page straight away', (tester) async {
    final bloc = await pumpBuilderWithSheet(tester, TargetPlatform.iOS);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('builder'), findsNothing);
    unawaited(bloc.close());
    await tester.pump();
  }, timeout: const Timeout(Duration(seconds: 30)));
}
