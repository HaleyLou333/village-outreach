import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:village_outreach/app/app.dart';
import 'package:village_outreach/features/auth/auth_route_observer.dart';
import 'package:village_outreach/features/auth/screens/create_account_screen.dart';
import 'package:village_outreach/features/auth/screens/reset_password_screen.dart';
import 'package:village_outreach/features/auth/screens/sign_in_screen.dart';
import 'package:village_outreach/features/onboarding/onboarding_gate.dart';
import 'package:village_outreach/features/onboarding/onboarding_screen.dart';

import 'auth_flow_test.dart' show FakeAuthService, session;

const accountA = '00000000-0000-0000-0000-000000000001';
const accountB = '00000000-0000-0000-0000-000000000002';
const expiredMessage = 'Your session has expired. Please sign in again.';

Future<GlobalKey<NavigatorState>> mountGate(
  WidgetTester tester,
  FakeAuthService service, {
  WidgetBuilder? homeBuilder,
}) async {
  final navigator = GlobalKey<NavigatorState>();
  final observer = AuthRouteObserver();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      navigatorObservers: [observer],
      home: AuthGate(
        authService: service,
        routeObserver: observer,
        homeBuilder:
            homeBuilder ??
            (_) => Scaffold(body: Text('Home: ${service.current?.user.id}')),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return navigator;
}

Future<void> unmountGate(WidgetTester tester, FakeAuthService service) async {
  await tester.pumpWidget(const SizedBox());
  await service.events.close();
}

Future<void> pushPrivateRoute(
  WidgetTester tester,
  GlobalKey<NavigatorState> navigator,
) async {
  navigator.currentState!.push<void>(
    MaterialPageRoute(
      builder: (_) => const PopScope(
        canPop: false,
        child: Scaffold(body: Text('Private account A request')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      OnboardingGate.preferenceKey(accountA): true,
    });
  });

  testWidgets('Valid credentials enter authenticated home through the gate', (
    tester,
  ) async {
    final service = FakeAuthService();
    final navigator = await mountGate(tester, service);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'test@example.invalid',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
    final submit = find.widgetWithText(FilledButton, 'Sign In');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(service.signIns, 1);
    expect(find.text('Home: $accountA'), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    expect(navigator.currentState!.canPop(), isFalse);
    await unmountGate(tester, service);
  });

  testWidgets(
    'Signup with immediate session does not pop the authenticated root',
    (tester) async {
      final service = FakeAuthService()..signupCreatesSession = true;
      final navigator = await mountGate(tester, service);
      final create = find.text('Create an account');
      await tester.ensureVisible(create);
      await tester.pumpAndSettle();
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.byType(CreateAccountScreen), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Neighbor');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'test@example.invalid',
      );
      await tester.enterText(find.byType(TextFormField).at(2), 'test-password');
      final submit = find.byType(FilledButton);
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byType(CreateAccountScreen), findsNothing);
      expect(find.text('Home: $accountA'), findsOneWidget);
      expect(navigator.currentState!.canPop(), isFalse);
      await unmountGate(tester, service);
    },
  );

  testWidgets('Expired startup session is locked until valid SDK refresh', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..current = session(validFor: const Duration(minutes: -2));
    await mountGate(tester, service);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(expiredMessage), findsOneWidget);
    expect(find.text('Home: $accountA'), findsNothing);
    service.emit(AuthChangeEvent.tokenRefreshed, session());
    await tester.pumpAndSettle();
    expect(find.text('Home: $accountA'), findsOneWidget);
    expect(find.text(expiredMessage), findsNothing);
    await unmountGate(tester, service);
  });

  testWidgets('Expiry timer removes private route even without an auth event', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..current = session(validFor: const Duration(minutes: 3));
    final navigator = await mountGate(tester, service);
    await pushPrivateRoute(tester, navigator);
    expect(find.text('Private account A request'), findsOneWidget);
    await tester.pump(const Duration(minutes: 4));
    await tester.pumpAndSettle();
    expect(
      find.text('Private account A request', skipOffstage: false),
      findsNothing,
    );
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(expiredMessage), findsOneWidget);
    expect(navigator.currentState!.canPop(), isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    await unmountGate(tester, service);
  });

  testWidgets(
    'Sign-out removes guarded routes and dialogs, including back stack',
    (tester) async {
      final service = FakeAuthService()..current = session();
      final navigator = await mountGate(tester, service);
      await pushPrivateRoute(tester, navigator);
      navigator.currentState!.push<void>(
        DialogRoute<void>(
          context: navigator.currentContext!,
          builder: (_) =>
              const AlertDialog(title: Text('Private account A dialog')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Private account A dialog'), findsOneWidget);
      service.emit(AuthChangeEvent.signedOut, null);
      await tester.pumpAndSettle();
      expect(
        find.text('Private account A dialog', skipOffstage: false),
        findsNothing,
      );
      expect(
        find.text('Private account A request', skipOffstage: false),
        findsNothing,
      );
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(navigator.currentState!.canPop(), isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);
      await unmountGate(tester, service);
    },
  );

  testWidgets('Same-account refresh and repeated sign-in preserve open draft', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..current = session(validFor: const Duration(minutes: 3));
    final navigator = await mountGate(tester, service);
    navigator.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold(body: TextField())),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Keep this unsaved request');
    service.emit(AuthChangeEvent.tokenRefreshed, session());
    await tester.pumpAndSettle();
    service.emit(AuthChangeEvent.signedIn, service.current);
    await tester.pumpAndSettle();
    // The old expiry timer must have been cancelled.
    await tester.pump(const Duration(minutes: 4));
    await tester.pumpAndSettle();
    expect(find.text('Keep this unsaved request'), findsOneWidget);
    expect(navigator.currentState!.canPop(), isTrue);
    await unmountGate(tester, service);
  });

  testWidgets(
    'Account switch clears protected routes and isolates onboarding',
    (tester) async {
      final service = FakeAuthService()..current = session();
      final navigator = await mountGate(tester, service);
      await pushPrivateRoute(tester, navigator);
      // Account identity, not just the event type, defines the boundary.
      service.emit(AuthChangeEvent.tokenRefreshed, session(userId: accountB));
      await tester.pumpAndSettle();
      expect(
        find.text('Private account A request', skipOffstage: false),
        findsNothing,
      );
      expect(find.text('Home: $accountA', skipOffstage: false), findsNothing);
      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(navigator.currentState!.canPop(), isFalse);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Home: $accountB'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(OnboardingGate.preferenceKey(accountA)), isTrue);
      expect(prefs.getBool(OnboardingGate.preferenceKey(accountB)), isTrue);
      // A queued event for the old account must not replace the SDK's account.
      service.events.add(
        AuthState(AuthChangeEvent.tokenRefreshed, session(userId: accountA)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Home: $accountB'), findsOneWidget);
      expect(find.text('Home: $accountA'), findsNothing);
      service.emit(AuthChangeEvent.signedIn, session(userId: accountA));
      await tester.pumpAndSettle();
      expect(find.text('Home: $accountA'), findsOneWidget);
      expect(find.text('Home: $accountB', skipOffstage: false), findsNothing);
      expect(find.byType(OnboardingScreen), findsNothing);
      await unmountGate(tester, service);
    },
  );

  testWidgets('Revoked session stays locked when an old token is replayed', (
    tester,
  ) async {
    final oldSession = session();
    final service = FakeAuthService()..current = oldSession;
    final navigator = await mountGate(tester, service);
    await pushPrivateRoute(tester, navigator);
    service.events.addError(
      const AuthException(
        'private diagnostics',
        code: 'refresh_token_not_found',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(expiredMessage), findsOneWidget);
    expect(
      find.text('Private account A request', skipOffstage: false),
      findsNothing,
    );
    service.emit(AuthChangeEvent.tokenRefreshed, oldSession);
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    service.emit(
      AuthChangeEvent.signedIn,
      session(validFor: const Duration(hours: 2)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Home: $accountA'), findsOneWidget);
    expect(find.text(expiredMessage), findsNothing);
    await unmountGate(tester, service);
  });

  testWidgets('Switching accounts abandons the previous recovery screen', (
    tester,
  ) async {
    final service = FakeAuthService()..current = session();
    await mountGate(tester, service);
    service.emit(AuthChangeEvent.passwordRecovery, session());
    await tester.pumpAndSettle();
    expect(find.byType(ResetPasswordScreen), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'private-password',
    );
    service.emit(AuthChangeEvent.signedIn, session(userId: accountB));
    await tester.pumpAndSettle();
    expect(find.byType(ResetPasswordScreen), findsNothing);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Home: $accountB'), findsOneWidget);
    await unmountGate(tester, service);
  });

  testWidgets('Rapid sign-out and same-account sign-in remounts private home', (
    tester,
  ) async {
    final service = FakeAuthService()..current = session();
    await mountGate(
      tester,
      service,
      homeBuilder: (_) => const Scaffold(body: TextField()),
    );
    await tester.enterText(find.byType(TextField), 'Private unsaved draft');
    service.emit(AuthChangeEvent.signedOut, null);
    service.emit(AuthChangeEvent.signedIn, session());
    await tester.pumpAndSettle();
    expect(find.text('Private unsaved draft'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    await unmountGate(tester, service);
  });

  testWidgets('Resume locks if the SDK session disappeared in background', (
    tester,
  ) async {
    final service = FakeAuthService()..current = session();
    final navigator = await mountGate(tester, service);
    await pushPrivateRoute(tester, navigator);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    service.current = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(
      find.text('Private account A request', skipOffstage: false),
      findsNothing,
    );
    expect(navigator.currentState!.canPop(), isFalse);
    await unmountGate(tester, service);
  });

  testWidgets('Valid existing session and onboarding survive gate restart', (
    tester,
  ) async {
    final service = FakeAuthService()..current = session();
    await mountGate(tester, service);
    expect(find.text('Home: $accountA'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await mountGate(tester, service);
    expect(find.text('Home: $accountA'), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);
    await unmountGate(tester, service);
  });
}
