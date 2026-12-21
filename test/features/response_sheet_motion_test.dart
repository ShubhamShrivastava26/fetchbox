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

void main() {
  /// Opens the sheet with a failed run and returns where its title sits one
  /// frame later and once everything has settled.
  Future<(double, double)> openSheet(WidgetTester tester, {required bool reduceMotion}) async {
    final bloc = RequestRunBloc(memoryRepository(), FakeExecutor());
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        builder:
            (context, child) =>
                MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion), child: child!),
        home: BlocProvider.value(
          value: bloc,
          child: const Scaffold(body: Stack(fit: StackFit.expand, children: [Text('builder'), ResponseSheet()])),
        ),
      ),
    );
    // An undefined variable fails straight away, which opens the sheet.
    bloc.add(const RunSendRequested(RequestDraft(id: 'r', url: '{{nope}}/x'), VariableResolver([])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final first = tester.getTopLeft(find.text('Request failed')).dy;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final last = tester.getTopLeft(find.text('Request failed')).dy;
    unawaited(bloc.close());
    await tester.pump();
    return (first, last);
  }

  testWidgets('the sheet springs into place normally', (tester) async {
    final (first, last) = await openSheet(tester, reduceMotion: false);
    expect(first, greaterThan(last + 1), reason: 'still rising after one frame');
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets('with reduce motion the sheet is in place on the first frame', (tester) async {
    final (first, last) = await openSheet(tester, reduceMotion: true);
    expect(first, moreOrLessEquals(last));
  }, timeout: const Timeout(Duration(seconds: 30)));
}
