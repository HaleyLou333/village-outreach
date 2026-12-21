import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';

import 'package:village_outreach/features/resources/models/community_resource.dart';
import 'package:village_outreach/features/resources/screens/resource_screen.dart';
import 'package:village_outreach/features/resources/services/location_service.dart';
import 'package:village_outreach/features/resources/services/resource_service.dart';

CommunityResource makeResource({
  String id = '4b79cf48-a7c2-4b97-9543-f4cef86ffc2f',
  String name = 'Downtown Library',
}) {
  return CommunityResource.fromJson({
    'id': id,
    'name': name,
    'category': 'library',
    'area': 'Oklahoma City Metro',
    'address': '300 Park Avenue',
    'latitude': 35.46879,
    'longitude': -97.518,
    'phone': '405-555-0100',
    'website': 'https://example.com/library',
    'source_url': 'https://example.com/source',
    'last_verified_at': '2026-11-10T00:00:00Z',
  });
}

class FakeResourceRepository implements ResourceRepository {
  List<CommunityResource> resources = [makeResource()];

  bool shouldFail = false;
  Object? failure;
  final List<int> offsets = [];
  int calls = 0;

  String? lastArea;
  double? lastLatitude;
  double? lastLongitude;
  double? lastRadius;
  String? lastDetailId;

  @override
  Future<List<CommunityResource>> getResources({
    String? area,
    String? category,
    double? latitude,
    double? longitude,
    double? radiusKm,
    int limit = 100,
    int offset = 0,
  }) async {
    calls++;
    offsets.add(offset);

    lastArea = area;
    lastLatitude = latitude;
    lastLongitude = longitude;
    lastRadius = radiusKm;

    if (failure != null) throw failure!;
    if (shouldFail) {
      throw Exception('Resource service unavailable');
    }

    return resources.skip(offset).take(limit).toList();
  }

  @override
  Future<CommunityResource> getResourceDetail(String resourceId) async {
    lastDetailId = resourceId;
    return resources.firstWhere((resource) => resource.id == resourceId);
  }
}

class FakeLocationRepository implements ResourceLocationRepository {
  ResourceLocationResult result;

  FakeLocationRepository(this.result);

  @override
  Future<ResourceLocationResult> getCurrentLocation() async {
    return result;
  }
}

Future<void> openResources(
  WidgetTester tester, {
  required FakeResourceRepository repository,
  ResourceLocationResult location = const ResourceLocationResult(
    status: ResourceLocationStatus.permissionDenied,
  ),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ResourceScreen(
        repository: repository,
        locationRepository: FakeLocationRepository(location),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find.byType(Scrollable).first,
  );

  await tester.pumpAndSettle();
}

void main() {
  group('CCVO-123 resource recovery', () {
    testWidgets(
      'same area failure retains data and retry refreshes the first page',
      (tester) async {
        final repository = FakeResourceRepository();
        await openResources(tester, repository: repository);
        repository.failure = const RequestApiException(
          'private',
          statusCode: 503,
        );
        await tester.tap(find.byTooltip('Search area'));
        await tester.pumpAndSettle();
        final notice = find.text(AppStrings('en').retainedResultsNotice);
        await scrollTo(tester, notice);
        expect(notice, findsOneWidget);
        final resource = find.text('Downtown Library');
        await scrollTo(tester, resource);
        expect(resource, findsOneWidget);

        repository.failure = null;
        repository.resources = [];
        final retry = find.text('Retry', skipOffstage: false);
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(repository.offsets, [0, 0, 0]);
        expect(
          find.text('Downtown Library', skipOffstage: false),
          findsNothing,
        );
        expect(find.text(AppStrings('en').retainedResultsNotice), findsNothing);
        await scrollTo(tester, find.textContaining('No resources found'));
      },
    );

    testWidgets(
      'changing areas discards prior resources on temporary failure',
      (tester) async {
        final repository = FakeResourceRepository();
        await openResources(tester, repository: repository);
        repository.failure = const RequestApiException(
          'timeout',
          kind: ApiFailure.timeout,
        );
        await tester.enterText(find.byType(TextField), 'Orlando');
        await tester.tap(find.byTooltip('Search area'));
        await tester.pumpAndSettle();
        expect(repository.lastArea, 'Orlando');
        expect(
          find.text('Downtown Library', skipOffstage: false),
          findsNothing,
        );
        expect(
          find.text(
            AppStrings('en').retainedResultsNotice,
            skipOffstage: false,
          ),
          findsNothing,
        );
        await scrollTo(tester, find.text('Retry'));
      },
    );

    testWidgets('pagination retry uses raw offset despite duplicate IDs', (
      tester,
    ) async {
      final repository = FakeResourceRepository()
        ..resources = [
          ...List.filled(100, makeResource()),
          makeResource(id: 'next-resource', name: 'Second library'),
        ];
      await openResources(tester, repository: repository);
      final more = find.text('Load more resources');
      await scrollTo(tester, more);
      repository.failure = const RequestApiException(
        'timeout',
        kind: ApiFailure.timeout,
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(repository.offsets, [0, 100]);
      expect(
        find.text('Downtown Library', skipOffstage: false),
        findsOneWidget,
      );

      repository.failure = null;
      final retry = find.text('Retry');
      await scrollTo(tester, retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(repository.offsets, [0, 100, 100]);
      await scrollTo(tester, find.text('Second library'));
      expect(
        find.text('Downtown Library', skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('Second library'), findsOneWidget);
    });
  });

  group('CCVO-69 Resource Discovery', () {
    testWidgets('Loads resources for the default area', (tester) async {
      final repository = FakeResourceRepository();

      await openResources(tester, repository: repository);

      expect(repository.lastArea, 'Oklahoma City Metro');

      await scrollTo(tester, find.text('Downtown Library'));

      expect(find.text('Downtown Library'), findsOneWidget);

      expect(find.text('1 resources found'), findsOneWidget);
    });

    testWidgets('Supports manual area searches', (tester) async {
      final repository = FakeResourceRepository();

      await openResources(tester, repository: repository);

      await tester.enterText(find.byType(TextField), 'Phoenix');

      await tester.tap(find.byTooltip('Search area'));

      await tester.pumpAndSettle();

      expect(repository.lastArea, 'Phoenix');
      expect(repository.lastLatitude, isNull);
      expect(repository.lastLongitude, isNull);
      expect(repository.calls, 2);
    });

    testWidgets('Uses GPS coordinates when available', (tester) async {
      final repository = FakeResourceRepository();

      await openResources(
        tester,
        repository: repository,
        location: const ResourceLocationResult(
          status: ResourceLocationStatus.available,
          latitude: 35.4676,
          longitude: -97.5164,
        ),
      );

      await tester.tap(find.text('Use my current location'));

      await tester.pumpAndSettle();

      expect(repository.lastArea, isNull);
      expect(repository.lastLatitude, 35.4676);
      expect(repository.lastLongitude, -97.5164);
      expect(repository.lastRadius, 25);

      expect(find.text('Showing resources within 25 km'), findsOneWidget);
    });

    testWidgets('Denied location preserves manual resource access', (
      tester,
    ) async {
      final repository = FakeResourceRepository();

      await openResources(tester, repository: repository);

      await tester.tap(find.text('Use my current location'));

      await tester.pumpAndSettle();

      expect(
        find.text(
          'Location permission was denied. '
          'You can still search by area.',
        ),
        findsOneWidget,
      );

      expect(repository.calls, 1);

      await scrollTo(tester, find.text('Downtown Library'));

      expect(find.text('Downtown Library'), findsOneWidget);
    });

    testWidgets('Displays empty resource results', (tester) async {
      final repository = FakeResourceRepository()..resources = [];

      await openResources(tester, repository: repository);

      await scrollTo(tester, find.textContaining('No resources found'));

      expect(find.textContaining('No resources found'), findsOneWidget);
    });

    testWidgets('Empty nearby search falls back to the default area', (
      tester,
    ) async {
      final repository = FakeResourceRepository()..resources = [];

      await openResources(
        tester,
        repository: repository,
        location: const ResourceLocationResult(
          status: ResourceLocationStatus.available,
          latitude: 35.4676,
          longitude: -97.5164,
        ),
      );
      await tester.tap(find.text('Use my current location'));
      await tester.pumpAndSettle();

      final browseDefaultArea = find.text('Browse Oklahoma City Metro');
      await scrollTo(tester, browseDefaultArea);
      expect(
        find.text('No resources found within 25 km of your location.'),
        findsOneWidget,
      );

      repository.resources = [makeResource()];
      await tester.tap(browseDefaultArea);
      await tester.pumpAndSettle();

      expect(repository.lastArea, 'Oklahoma City Metro');
      expect(repository.lastLatitude, isNull);
      expect(repository.lastLongitude, isNull);
      expect(repository.lastRadius, isNull);
      await scrollTo(tester, find.text('Downtown Library'));
      expect(find.text('Downtown Library'), findsOneWidget);
    });

    testWidgets('Displays an API failure and allows retry', (tester) async {
      final repository = FakeResourceRepository()..shouldFail = true;

      await openResources(tester, repository: repository);

      await scrollTo(tester, find.text('Retry'));

      expect(
        find.textContaining('Resources could not be loaded'),
        findsOneWidget,
      );

      repository.shouldFail = false;

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.text('Downtown Library'));

      expect(find.text('Downtown Library'), findsOneWidget);

      expect(repository.calls, 2);
    });

    testWidgets('Opens the selected resource details', (tester) async {
      final repository = FakeResourceRepository();

      await openResources(tester, repository: repository);

      await scrollTo(tester, find.text('Downtown Library'));

      await tester.tap(find.text('Downtown Library'));

      await tester.pumpAndSettle();

      expect(repository.lastDetailId, makeResource().id);

      expect(find.text('Downtown Library'), findsWidgets);

      expect(find.text('300 Park Avenue'), findsWidgets);
    });
  });
}
