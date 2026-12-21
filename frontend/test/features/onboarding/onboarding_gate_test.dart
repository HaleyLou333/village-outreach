import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/features/onboarding/onboarding_gate.dart';
import 'package:village_outreach/features/onboarding/onboarding_screen.dart';

Widget app(String id) => MaterialApp(
  home: OnboardingGate(
    key: ValueKey(id),
    userId: id,
    homeBuilder: (_) => const Scaffold(body: Text('Home')),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('skip persists across remount and accounts remain independent', (
    tester,
  ) async {
    await tester.pumpWidget(app('a'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(OnboardingGate.preferenceKey('a')), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app('a'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    await tester.pumpWidget(app('b'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.pumpWidget(app('a'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Get Started persists completion', (tester) async {
    await tester.pumpWidget(app('a'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        OnboardingGate.preferenceKey('a'),
      ),
      isTrue,
    );
  });
}
