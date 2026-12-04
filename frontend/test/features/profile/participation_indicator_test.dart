import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/features/profile/participation_indicator.dart';

void main() {
  test('parses only public participation count', () {
    expect(
      parseParticipation({
        'completed_assistance_count': 3,
        'definition': 'test',
      }),
      3,
    );
    expect(
      () => parseParticipation({'completed_assistance_count': -1}),
      throwsFormatException,
    );
    expect(() => parseParticipation({}), throwsFormatException);
  });
  Future<void> mount(WidgetTester tester, Future<int> Function() load) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ParticipationIndicator(load: load)),
      ),
    );
  }

  testWidgets('loading and neutral empty state', (tester) async {
    final pending = Completer<int>();
    await mount(tester, () => pending.future);
    expect(find.text('Loading participation…'), findsOneWidget);
    pending.complete(0);
    await tester.pumpAndSettle();
    expect(find.text('No completed participation recorded'), findsOneWidget);
    expect(
      find.text('This is not identity verification or a safety guarantee.'),
      findsOneWidget,
    );
  });
  testWidgets('positive count', (tester) async {
    await mount(tester, () async => 4);
    await tester.pumpAndSettle();
    expect(find.text('Completed requests: 4'), findsOneWidget);
  });
  testWidgets('failure and retry', (tester) async {
    var calls = 0;
    await mount(tester, () async {
      if (++calls == 1) throw StateError('private error');
      return 2;
    });
    await tester.pumpAndSettle();
    expect(find.text('Participation unavailable'), findsOneWidget);
    expect(find.textContaining('private error'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Completed requests: 2'), findsOneWidget);
  });
}
