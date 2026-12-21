import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/features/requests/ratings/request_rating.dart';
import 'package:village_outreach/features/requests/ratings/request_rating_panel.dart';
import 'package:village_outreach/features/requests/ratings/request_rating_repository.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';

class FakeRatings implements RequestRatingRepository {
  RequestRating rating = const RequestRating();
  bool restricted = false;
  bool fail = false;
  int loads = 0;
  final submissions = <int>[];
  @override
  Future<RequestRating> load(String requestId) async {
    loads++;
    if (restricted) {
      throw const RequestApiException('Forbidden', statusCode: 403);
    }
    return rating;
  }

  @override
  Future<RequestRating> submit(String requestId, int score) async {
    submissions.add(score);
    if (fail) throw const RequestApiException('Unavailable', statusCode: 503);
    return rating = RequestRating(submittedScore: score);
  }
}

Future<void> mount(
  WidgetTester tester,
  FakeRatings repo, {
  bool completed = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: RequestRatingPanel(
            requestId: 'r1',
            repository: repo,
            completed: completed,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> selectAndSubmit(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('rating-star-4')));
  await tester.pump();
  await tester.tap(find.text('Submit rating'));
  await tester.pumpAndSettle();
}

void main() {
  test('rating parser validates scores and protects mutual disclosure', () {
    expect(
      RequestRating.fromJson({'submitted_score': null, 'received_score': 5})
          .receivedScore,
      isNull,
    );
    expect(
      RequestRating.fromJson({'submitted_score': 4, 'received_score': 5})
          .receivedScore,
      5,
    );
    expect(
      () => RequestRating.fromJson({'submitted_score': 6}),
      throwsFormatException,
    );
  });
  testWidgets('active or canceled request does not load ratings', (
    tester,
  ) async {
    final repo = FakeRatings();
    await mount(tester, repo, completed: false);
    expect(repo.loads, 0);
    expect(find.text('Submit rating'), findsNothing);
  });
  testWidgets('ineligible participant cannot access form', (tester) async {
    await mount(tester, FakeRatings()..restricted = true);
    expect(find.text('Submit rating'), findsNothing);
  });
  testWidgets('successful submission waits then reveals received score', (
    tester,
  ) async {
    final repo = FakeRatings();
    await mount(tester, repo);
    await selectAndSubmit(tester);
    expect(repo.submissions, [4]);
    expect(find.text('Waiting for the other participant'), findsOneWidget);
    expect(find.text('Submit rating'), findsNothing);
    repo.rating = const RequestRating(submittedScore: 4, receivedScore: 5);
    await tester.tap(find.text('Refresh rating status'));
    await tester.pumpAndSettle();
    expect(find.text('Rating received: 5/5'), findsOneWidget);
  });
  testWidgets('failed submission retains score for retry', (tester) async {
    final repo = FakeRatings()..fail = true;
    await mount(tester, repo);
    await selectAndSubmit(tester);
    expect(find.text('Selected: 4/5'), findsOneWidget);
    repo.fail = false;
    expect(
      find.text(
        'The service is temporarily unavailable. Please try again later.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry submission'));
    await tester.pumpAndSettle();
    expect(repo.submissions, [4, 4]);
    expect(find.text('Your rating was saved'), findsOneWidget);
  });
}
