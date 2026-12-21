import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/onboarding/onboarding_screen.dart';

void main() {
  testWidgets('walkthrough navigates and finishes explicitly', (tester) async {
    var finished = 0;
    await tester.pumpWidget(
      MaterialApp(home: OnboardingScreen(onFinished: () => finished++)),
    );
    expect(find.text('Step 1 of 6'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 6'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('call 911'), findsOneWidget);
    expect(finished, 0);
    await tester.tap(find.text('Get Started'));
    expect(finished, 1);
  });

  testWidgets('skip works immediately', (tester) async {
    var finished = false;
    await tester.pumpWidget(
      MaterialApp(home: OnboardingScreen(onFinished: () => finished = true)),
    );
    await tester.tap(find.text('Skip'));
    expect(finished, isTrue);
  });

  test('Spanish catalog covers every page', () {
    final strings = AppStrings('es');
    expect(strings.onboardingPages.length, 6);
    expect(strings.onboardingPages.last.$2, contains('911'));
    expect(strings.onboardingNext, 'Siguiente');
  });
}
