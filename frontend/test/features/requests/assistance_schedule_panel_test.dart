import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_schedule_panel.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_schedule_repository.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_schedule_time.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_window.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';

AssistanceWindow window(
  AssistanceWindowStatus status, {
  String id = 'w1',
  String? replacesWindowId,
}) {
  final now = DateTime.now().toUtc();
  return AssistanceWindow(
    id: id,
    requestId: 'r1',
    proposerId: 'owner',
    confirmerId: null,
    replacesWindowId: replacesWindowId,
    startsAt: now.add(const Duration(days: 2)),
    endsAt: now.add(const Duration(days: 2, hours: 2)),
    createdAt: now,
    status: status,
  );
}

class FakeScheduleRepository implements AssistanceScheduleRepository {
  FakeScheduleRepository([this.rows = const []]);
  List<AssistanceWindow> rows;
  Object? error;
  int loads = 0;
  final confirmed = <String>[];
  final declined = <String>[];
  final replacementTargets = <String?>[];

  @override
  Future<List<AssistanceWindow>> list(
    String requestId, {
    int limit = 20,
    int offset = 0,
  }) async {
    expect(requestId, 'r1');
    loads++;
    if (error != null) {
      throw error!;
    }
    return rows.skip(offset).take(limit).toList();
  }

  @override
  Future<AssistanceWindow> confirm(String requestId, String windowId) async {
    expect(requestId, 'r1');
    confirmed.add(windowId);
    final result = window(AssistanceWindowStatus.confirmed, id: windowId);
    rows = [result];
    return result;
  }

  @override
  Future<AssistanceWindow> decline(String requestId, String windowId) async {
    expect(requestId, 'r1');
    declined.add(windowId);
    final result = window(AssistanceWindowStatus.declined, id: windowId);
    rows = [result];
    return result;
  }

  @override
  Future<AssistanceWindow> propose(
    String requestId,
    AssistanceInterval interval, {
    required String idempotencyKey,
    String? replacesWindowId,
  }) async {
    replacementTargets.add(replacesWindowId);
    if (replacesWindowId != null) {
      final replacement = window(
        AssistanceWindowStatus.pending,
        id: 'w2',
        replacesWindowId: replacesWindowId,
      );
      rows = [...rows, replacement];
      return replacement;
    }
    throw UnimplementedError(
      'Proposal submission is covered by live acceptance testing.',
    );
  }
}

Future<void> mountPanel(
  WidgetTester tester,
  FakeScheduleRepository repo, {
  String user = 'helper',
  bool active = true,
  bool spanish = false,
}) async {
  final language = AppLanguageController();
  if (spanish) {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() => language.select('es'));
  }
  await tester.pumpWidget(
    AppLanguageScope(
      controller: language,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssistanceSchedulePanel(
              repository: repo,
              requestId: 'r1',
              userId: user,
              active: active,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(language.dispose);
}

void main() {
  for (final spanish in [false, true]) {
    testWidgets('CCVO-123 schedule timeout recovery (Spanish: $spanish)', (
      tester,
    ) async {
      final repo = FakeScheduleRepository()
        ..error = const RequestApiException(
          'private trace',
          kind: ApiFailure.timeout,
        );
      await mountPanel(tester, repo, spanish: spanish);
      expect(
        find.text(
          AppStrings(spanish ? 'es' : 'en')
              .apiFailureMessage(ApiFailure.timeout),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('private trace'), findsNothing);
      repo.error = null;
      await tester.tap(
        find.text(spanish ? 'Actualizar horario' : 'Refresh schedule'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          spanish
              ? 'Aún no hay horarios de asistencia.'
              : 'No assistance windows yet.',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets(
    'rescheduling preserves the confirmed time while review is pending',
    (tester) async {
      final repo = FakeScheduleRepository([
        window(AssistanceWindowStatus.confirmed),
      ]);
      await mountPanel(tester, repo, user: 'owner');

      final reschedule = find.widgetWithText(FilledButton, 'Reschedule');
      expect(reschedule, findsOneWidget);
      await tester.tap(reschedule);
      await tester.pumpAndSettle();
      expect(find.text('Propose replacement time'), findsOneWidget);

      final now = DateTime.now().toUtc();
      Navigator.of(tester.element(find.byType(AlertDialog))).pop(
        AssistanceInterval(
          now.add(const Duration(days: 3)),
          now.add(const Duration(days: 3, hours: 1)),
          now: now,
        ),
      );
      await tester.pumpAndSettle();

      expect(repo.replacementTargets, ['w1']);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Replacement pending'), findsOneWidget);
      expect(find.text('Confirm'), findsNothing);
    },
  );

  testWidgets('renders scheduling panel and empty history', (tester) async {
    await mountPanel(tester, FakeScheduleRepository());
    expect(find.text('Assistance schedule'), findsOneWidget);
    expect(find.text('No assistance windows yet.'), findsOneWidget);
    expect(find.text('Propose assistance window'), findsOneWidget);
  });
  testWidgets('pending proposal exposes participant actions', (tester) async {
    await mountPanel(
      tester,
      FakeScheduleRepository([window(AssistanceWindowStatus.pending)]),
    );
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('Propose different time'), findsOneWidget);
    expect(find.textContaining(' UTC'), findsOneWidget);
  });
  testWidgets('proposer cannot respond to own proposal', (tester) async {
    await mountPanel(
      tester,
      FakeScheduleRepository([window(AssistanceWindowStatus.pending)]),
      user: 'owner',
    );
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Decline'), findsNothing);
    expect(find.text('Propose different time'), findsOneWidget);
  });
  testWidgets('confirm sends correct ID and refreshes status', (tester) async {
    final repo = FakeScheduleRepository([
      window(AssistanceWindowStatus.pending),
    ]);
    await mountPanel(tester, repo);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();
    expect(repo.confirmed, ['w1']);
    expect(repo.loads, 2);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
  });
  testWidgets('decline sends correct ID and refreshes status', (tester) async {
    final repo = FakeScheduleRepository([
      window(AssistanceWindowStatus.pending),
    ]);
    await mountPanel(tester, repo);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Decline'));
    await tester.pumpAndSettle();
    expect(repo.declined, ['w1']);
    expect(repo.loads, 2);
    expect(find.text('Declined'), findsOneWidget);
    expect(find.text('Propose assistance window'), findsOneWidget);
  });
  testWidgets('superseded proposal displays revised history', (tester) async {
    await mountPanel(
      tester,
      FakeScheduleRepository([
        window(AssistanceWindowStatus.superseded),
        window(AssistanceWindowStatus.pending, id: 'w2'),
      ]),
    );
    expect(find.text('Revised'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
  });
  testWidgets('closed request keeps confirmed schedule read-only', (
    tester,
  ) async {
    await mountPanel(
      tester,
      FakeScheduleRepository([window(AssistanceWindowStatus.confirmed)]),
      active: false,
    );
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Propose assistance window'), findsNothing);
    expect(find.text('Propose different time'), findsNothing);
    expect(find.text('Reschedule'), findsNothing);
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Decline'), findsNothing);
  });
  testWidgets('403 hides all scheduling mutation controls', (tester) async {
    final repo = FakeScheduleRepository()
      ..error = const RequestApiException('Forbidden', statusCode: 403);
    await mountPanel(tester, repo);
    expect(find.textContaining('for participants only'), findsOneWidget);
    expect(find.text('Propose assistance window'), findsNothing);
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Decline'), findsNothing);
  });
  testWidgets('load error recovers on refresh', (tester) async {
    final repo = FakeScheduleRepository()..error = StateError('Offline');
    await mountPanel(tester, repo);
    expect(find.text('Unable to load schedule.'), findsOneWidget);
    repo.error = null;
    await tester.tap(find.widgetWithText(OutlinedButton, 'Refresh schedule'));
    await tester.pumpAndSettle();
    expect(repo.loads, 2);
    expect(find.text('Unable to load schedule.'), findsNothing);
    expect(find.text('No assistance windows yet.'), findsOneWidget);
  });
  testWidgets('Spanish scheduling labels are displayed', (tester) async {
    await mountPanel(
      tester,
      FakeScheduleRepository([window(AssistanceWindowStatus.pending)]),
      spanish: true,
    );
    expect(find.text('Horario de asistencia'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text('Confirmar'), findsOneWidget);
    expect(find.text('Rechazar'), findsOneWidget);
    expect(find.text('Actualizar horario'), findsOneWidget);
  });
  testWidgets('inactive request hides mutation controls', (tester) async {
    await mountPanel(
      tester,
      FakeScheduleRepository([window(AssistanceWindowStatus.pending)]),
      active: false,
    );
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Decline'), findsNothing);
    expect(find.text('Propose different time'), findsNothing);
  });
}
