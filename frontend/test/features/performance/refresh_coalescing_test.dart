import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/features/offers/services/offer_service.dart';
import 'package:village_outreach/features/profile/profile_service.dart';
import 'package:village_outreach/features/profile/user_profile.dart';
import 'package:village_outreach/features/requests/models/help_request.dart';
import 'package:village_outreach/features/requests/screens/request_detail_screen.dart';

import '../../profile_screen_test.dart' as profiles;
import '../../request_detail_screen_test.dart' as details;

class _DelayedRequestRepository extends details.FakeRequestRepository {
  _DelayedRequestRepository() : super(details.makeRequest());

  int reads = 0;
  Completer<HelpRequest>? pending;

  @override
  Future<HelpRequest> getRequestDetail(String id) async {
    reads++;
    final response = pending;
    return response == null ? request : await response.future;
  }
}

class _DelayedIdentity extends details.FakeProfileService {
  _DelayedIdentity() : super(details.ownerId);

  int reads = 0;
  Completer<UserProfile>? pending;

  Future<UserProfile> fixture() => super.getProfile();

  @override
  Future<UserProfile> getProfile() async {
    reads++;
    final response = pending;
    return response == null ? await fixture() : await response.future;
  }
}

class _DelayedSettings extends profiles.FakeAccountProfileService {
  Completer<UserProfile>? pending;
  int photoReads = 0;
  int progressReads = 0;

  @override
  Future<UserProfile> getProfile() async {
    final response = pending;
    if (response == null) return super.getProfile();
    loadCalls++;
    return response.future;
  }

  @override
  Future<Uint8List?> getPhoto() async {
    photoReads++;
    return super.getPhoto();
  }

  @override
  Future<VolunteerProgress> getVolunteerProgress() async {
    progressReads++;
    return super.getVolunteerProgress();
  }

  @override
  Future<int> getParticipation(String userId) async => 2;

  List<int> get counts => [loadCalls, photoReads, progressReads];
}

Finder _refresh(String tooltip) => find.byWidgetPredicate(
  (widget) => widget is IconButton && widget.tooltip == tooltip,
);

List<int> _delta(List<int> before, List<int> after) =>
    List.generate(after.length, (i) => after[i] - before[i]);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('repeated detail refresh uses one detail and one identity read', (
    tester,
  ) async {
    final repository = _DelayedRequestRepository();
    final identity = _DelayedIdentity();
    addTearDown(identity.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: RequestDetailScreen(
          requestId: details.requestId,
          requestRepository: repository,
          profileService: identity,
          offerRepository: MockOfferRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fixture = await identity.fixture();
    final before = [repository.reads, identity.reads];
    final detail = repository.pending = Completer<HelpRequest>();
    final profile = identity.pending = Completer<UserProfile>();
    final refresh = _refresh('Refresh request');
    final action = tester.widget<IconButton>(refresh).onPressed!;

    // Invoke callbacks already queued in the same frame, before the UI rebuild.
    for (var i = 0; i < 3; i++) {
      action();
    }
    await tester.pump();
    final disabled = tester.widget<IconButton>(refresh).onPressed == null;
    repository.pending = null;
    identity.pending = null;
    detail.complete(repository.request);
    profile.complete(fixture);
    await tester.pumpAndSettle();

    final measured = _delta(before, [repository.reads, identity.reads]);
    expect(measured, [1, 1], reason: 'Ordered counts: detail, identity');
    expect(disabled, isTrue, reason: 'Refresh disabled during reads');

    final settled = [repository.reads, identity.reads];
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(_delta(settled, [repository.reads, identity.reads]), [1, 1]);
  });

  testWidgets(
    'repeated settings refresh uses one profile, photo and progress read',
    (tester) async {
      final service = _DelayedSettings();
      addTearDown(service.dispose);
      await profiles.openProfile(tester, service);
      final before = service.counts;
      final profile = service.pending = Completer<UserProfile>();
      final refresh = _refresh('Refresh profile');
      final action = tester.widget<IconButton>(refresh).onPressed!;

      for (var i = 0; i < 3; i++) {
        action();
      }
      await tester.pump();
      final disabled = tester.widget<IconButton>(refresh).onPressed == null;
      service.pending = null;
      profile.complete(service.makeProfile());
      await tester.pumpAndSettle();

      expect(_delta(before, service.counts), [
        1,
        1,
        1,
      ], reason: 'Ordered counts: profile, photo, volunteer progress');
      expect(disabled, isTrue);

      final settled = service.counts;
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(_delta(settled, service.counts), [1, 1, 1]);
    },
  );

  testWidgets(
    'pending optional photo keeps settings usable without duplicate refresh',
    (tester) async {
      final photo = Completer<Uint8List?>();
      final service = _DelayedSettings()..pendingPhoto = photo.future;
      addTearDown(service.dispose);
      await profiles.openProfile(tester, service);
      final refresh = _refresh('Refresh profile');
      final disabled = tester.widget<IconButton>(refresh).onPressed == null;
      final profileVisible = find
          .byKey(const Key('profile-display-name'))
          .evaluate()
          .isNotEmpty;
      final loadingVisible = find
          .text('Loading profile photo…')
          .evaluate()
          .isNotEmpty;

      final action = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh;
      // Do not wait for a refresh to complete until the fake photo resolves.
      final first = action();
      final second = action();
      await tester.pump();
      service.pendingPhoto = null;
      photo.complete(null);
      await tester.pumpAndSettle();
      await Future.wait([first, second]);

      expect(service.counts, [
        1,
        1,
        1,
      ], reason: 'Ordered counts: profile, photo, volunteer progress');
      expect(disabled, isTrue);
      expect(profileVisible, isTrue);
      expect(loadingVisible, isTrue);
      expect(find.text('Loading profile photo…'), findsNothing);
      expect(tester.widget<IconButton>(refresh).onPressed, isNotNull);
    },
  );
}
