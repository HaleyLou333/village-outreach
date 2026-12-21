import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/requests/models/help_request.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';
import 'package:village_outreach/features/requests/screens/request_form_screen.dart';

import 'request_detail_screen_test.dart'
    show FakeRequestRepository, ownerId, requestId;

class CreateRepository extends FakeRequestRepository {
  CreateRepository(super.request);
  Map<String, dynamic>? submitted;
  @override
  Future<HelpRequest> createRequest({
    required Map<String, dynamic> data,
    required String idempotencyKey,
  }) async {
    submitted = Map.of(data);
    return request;
  }
}

class FailingCreateRepository extends CreateRepository {
  FailingCreateRepository(super.request);

  final pending = Completer<HelpRequest>();
  final keys = <String>[];
  final payloads = <Map<String, dynamic>>[];

  @override
  Future<HelpRequest> createRequest({
    required Map<String, dynamic> data,
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    payloads.add(Map.of(data));
    if (keys.length == 1) return pending.future;
    return request;
  }
}

void main() {
  testWidgets('CCVO-123 failed submit keeps draft and permits one safe retry', (
    tester,
  ) async {
    final repository = FailingCreateRepository(
      HelpRequest.fromJson({
        'id': requestId,
        'requester_id': ownerId,
        'title': 'Fixture',
        'description': 'Fixture',
        'category': 'FOOD_ASSISTANCE',
        'urgency': 'standard',
        'latitude': 35.47,
        'longitude': -97.52,
        'area': 'Nearby',
        'status': 'active',
        'created_at': '2026-11-01T12:00:00Z',
        'updated_at': '2026-11-01T12:00:00Z',
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RequestFormScreen(
          requestRepository: repository,
          nearbyArea: requestAreas.first,
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'My draft');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food Assistance').last);
    await tester.pumpAndSettle();
    final description = find.byType(TextFormField).last;
    await tester.ensureVisible(description);
    await tester.enterText(description, 'Please help with groceries.');
    await tester.pumpAndSettle();

    final submit = find.widgetWithText(FilledButton, 'Submit Request');
    await tester.scrollUntilVisible(
      submit,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(submit);
    // A second tap before the next frame must also be ignored.
    await tester.tap(submit);
    await tester.tap(submit);
    await tester.pump();
    expect(repository.keys, hasLength(1));
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saving...'))
          .onPressed,
      isNull,
    );

    repository.pending.completeError(
      const RequestApiException(
        'private stack trace',
        kind: ApiFailure.timeout,
      ),
    );
    await tester.pumpAndSettle();
    final error = find.text(
      AppStrings('en').apiFailureMessage(ApiFailure.timeout),
    );
    await tester.scrollUntilVisible(
      error,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(error, findsOneWidget);
    expect(find.textContaining('private stack trace'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.scrollUntilVisible(
      find.text('My draft'),
      -150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('My draft'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Please help with groceries.'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Please help with groceries.'), findsOneWidget);
    await tester.scrollUntilVisible(
      submit,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(repository.keys, hasLength(2));
    expect(repository.keys.first, repository.keys.last);
    expect(repository.payloads.first, repository.payloads.last);
  });

  testWidgets('Custom request submits without a template or AI', (
    tester,
  ) async {
    final repository = CreateRepository(
      HelpRequest.fromJson({
        'id': requestId,
        'requester_id': ownerId,
        'title': 'Fixture',
        'description': 'Fixture',
        'category': 'FOOD_ASSISTANCE',
        'urgency': 'standard',
        'latitude': 35.47,
        'longitude': -97.52,
        'area': 'Nearby',
        'status': 'active',
        'created_at': '2026-11-01T12:00:00Z',
        'updated_at': '2026-11-01T12:00:00Z',
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RequestFormScreen(
          requestRepository: repository,
          nearbyArea: requestAreas.first,
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'Custom title');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food Assistance').last);
    await tester.pumpAndSettle();
    final description = find.byType(TextFormField).last;
    await tester.ensureVisible(description);
    await tester.enterText(description, 'My own description');
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Submit Request');
    await tester.scrollUntilVisible(
      submit,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(repository.submitted?['description'], 'My own description');
    expect(repository.submitted?['category'], 'FOOD_ASSISTANCE');
  });

  testWidgets('Editing a nonpreset area preserves its location', (
    tester,
  ) async {
    final original = HelpRequest.fromJson({
      'id': requestId,
      'requester_id': ownerId,
      'title': 'Original title',
      'description': 'Need groceries.',
      'category': 'FOOD_ASSISTANCE',
      'urgency': 'standard',
      'latitude': 35.47,
      'longitude': -97.52,
      'area': 'Midtown Oklahoma City',
      'status': 'active',
      'created_at': '2026-11-01T12:00:00Z',
      'updated_at': '2026-11-01T12:00:00Z',
    });

    final repository = FakeRequestRepository(original);

    await tester.pumpWidget(
      MaterialApp(
        home: RequestFormScreen(
          existingRequest: original,
          requestRepository: repository,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Update the request title.
    final titleField = find.byType(TextFormField).first;

    await tester.enterText(titleField, 'Updated title');
    await tester.pumpAndSettle();

    // Locate the save button.
    final saveButton = find.text('Save Changes');

    // Scroll until the button is visible in the test viewport.
    await tester.scrollUntilVisible(
      saveButton,
      150,
      scrollable: find.byType(Scrollable).first,
    );

    // Ensure the button is fully visible before tapping.
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();

    // Save the updated request.
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    // Verify that the repository was updated exactly once.
    expect(repository.updateCalls, 1);

    // Verify that only the title was changed.
    expect(repository.lastChanges, {'title': 'Updated title'});

    // Verify that the original location was preserved.
    expect(repository.request.area, original.area);
    expect(repository.request.latitude, original.latitude);
    expect(repository.request.longitude, original.longitude);
  });
}
