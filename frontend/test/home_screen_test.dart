import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/core/preferences/distance_preference.dart';
import 'package:village_outreach/features/requests/widgets/request_card.dart';
import 'package:village_outreach/features/home/home_screen.dart';
import 'package:village_outreach/features/requests/models/help_request.dart';
import 'package:village_outreach/features/requests/screens/request_form_screen.dart';
import 'package:village_outreach/features/home/zip_code_service.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';
import 'package:village_outreach/features/resources/services/location_service.dart';

class FakeZipRepository implements ZipCodeRepository {
  @override
  Future<RequestArea> lookup(String zip) async {
    if (zip != '32801') throw StateError('Unknown ZIP');
    return const RequestArea('Orlando, FL, 32801', 28.54221, -81.3774);
  }
}

class FakeHomeLocation implements ResourceLocationRepository {
  const FakeHomeLocation(this.result);

  final ResourceLocationResult result;

  @override
  Future<ResourceLocationResult> getCurrentLocation() async => result;
}

const availableHomeLocation = FakeHomeLocation(
  ResourceLocationResult(
    status: ResourceLocationStatus.available,
    latitude: 35.471,
    longitude: -97.521,
  ),
);

class RequestSearchCall {
  final double latitude;
  final double longitude;
  final double radiusKm;
  final String? category;
  final String? urgency;
  final int limit;
  final int offset;

  const RequestSearchCall({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    required this.category,
    required this.urgency,
    required this.limit,
    required this.offset,
  });
}

typedef SearchHandler = Future<List<HelpRequest>> Function(
  RequestSearchCall call,
);

class FakeRequestRepository implements RequestRepository {
  final List<HelpRequest> requests = [];
  final List<double> searchedLongitudes = [];
  final List<RequestSearchCall> searchCalls = [];

  SearchHandler? searchHandler;

  @override
  Future<List<HelpRequest>> getNearbyRequests({
    required double latitude,
    required double longitude,
    double radiusKm = 10,
    String? category,
    String? urgency,
    int limit = 20,
    int offset = 0,
  }) async {
    final call = RequestSearchCall(
      latitude: latitude,
      longitude: longitude,
      radiusKm: radiusKm,
      category: category,
      urgency: urgency,
      limit: limit,
      offset: offset,
    );

    searchedLongitudes.add(longitude);
    searchCalls.add(call);

    if (searchHandler != null) {
      return searchHandler!(call);
    }

    final matching = requests.where((request) {
      if (!request.isActive) return false;
      if (Geolocator.distanceBetween(
            latitude,
            longitude,
            request.latitude,
            request.longitude,
          ) >
          radiusKm * 1000) {
        return false;
      }
      if (category != null && request.category != category) {
        return false;
      }
      if (urgency != null && request.urgency != urgency) {
        return false;
      }
      return true;
    }).toList();

    return matching.skip(offset).take(limit).toList();
  }

  @override
  Future<HelpRequest> getRequestDetail(String requestId) async {
    throw UnimplementedError();
  }

  @override
  Future<HelpRequest> createRequest({
    required Map<String, dynamic> data,
    required String idempotencyKey,
  }) async {
    final request = HelpRequest.fromJson({
      ...data,
      'id': 'created-request',
      'requester_id': 'requester',
      'status': 'active',
      'created_at': '2026-11-08T12:00:00Z',
      'updated_at': '2026-11-08T12:00:00Z',
    });

    requests.add(request);
    return request;
  }

  @override
  Future<HelpRequest> updateRequest({
    required String requestId,
    required Map<String, dynamic> changes,
  }) async {
    throw UnimplementedError();
  }
}

HelpRequest makeRequest(
  int index, {
  String category = 'FOOD_ASSISTANCE',
  String urgency = 'standard',
}) {
  return HelpRequest.fromJson({
    'id': 'request-$index',
    'requester_id': 'requester-$index',
    'title': 'Test Request $index',
    'description': 'A test request for the community.',
    'category': category,
    'urgency': urgency,
    'latitude': 35.4676,
    'longitude': -97.5164,
    'area': 'Oklahoma City Metro',
    'status': 'active',
    'created_at': '2026-11-08T12:00:00Z',
    'updated_at': '2026-11-08T12:00:00Z',
    'distance_km': 2.0,
  });
}

Future<void> loadHomeScreen(
  WidgetTester tester,
  FakeRequestRepository repository, {
  ResourceLocationRepository location = availableHomeLocation,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: HomeScreen(
        requestRepository: repository,
        locationRepository: location,
        zipRepository: FakeZipRepository(),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

Finder categoryDropdown() {
  return find.byWidgetPredicate(
    (widget) =>
        widget is DropdownButtonFormField<String?> &&
        widget.decoration.labelText == 'Category filter',
    skipOffstage: false,
  );
}

Finder urgencyDropdown() {
  return find.byWidgetPredicate(
    (widget) =>
        widget is DropdownButtonFormField<String?> &&
        widget.decoration.labelText == 'Urgency filter',
    skipOffstage: false,
  );
}

Finder distanceDropdown() {
  return find.byWidgetPredicate(
    (widget) =>
        widget is DropdownButtonFormField<double> &&
        widget.decoration.labelText == 'Distance filter',
    skipOffstage: false,
  );
}

Future<void> selectCategory(WidgetTester tester, String category) async {
  final dropdown = categoryDropdown();

  await tester.ensureVisible(dropdown);
  await tester.pumpAndSettle();

  await tester.tap(dropdown);
  await tester.pumpAndSettle();

  await tester.tap(find.text(category).last);
  await tester.pumpAndSettle();
}

Future<void> selectUrgency(WidgetTester tester, String urgency) async {
  final dropdown = urgencyDropdown();

  await tester.ensureVisible(dropdown);
  await tester.pumpAndSettle();

  await tester.tap(dropdown);
  await tester.pumpAndSettle();

  await tester.tap(find.text(urgency).last);
  await tester.pumpAndSettle();
}

Future<void> selectDistance(WidgetTester tester, String distance) async {
  final dropdown = distanceDropdown();

  await tester.ensureVisible(dropdown);
  await tester.pumpAndSettle();

  await tester.tap(dropdown);
  await tester.pumpAndSettle();

  await tester.tap(find.text(distance).last);
  await tester.pumpAndSettle();
}

Future<void> tapClearAll(WidgetTester tester) async {
  final button = find.byKey(
    const Key('clear-request-filters'),
    skipOffstage: false,
  );

  await tester.ensureVisible(button);
  await tester.pumpAndSettle();

  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Finds the refresh control even when the Home Screen has
/// been scrolled down to the filter controls.
Future<void> tapRefresh(WidgetTester tester) async {
  final refreshButton = find.byTooltip(
    'Refresh nearby requests',
    skipOffstage: false,
  );

  final scrollable = find.byType(Scrollable).first;

  await tester.scrollUntilVisible(refreshButton, -200, scrollable: scrollable);

  await tester.pumpAndSettle();
  await tester.tap(refreshButton);
  await tester.pumpAndSettle();
}

Future<void> fillRequestForm(WidgetTester tester, String title) async {
  await tester.tap(find.text('Request Help'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).at(0), title);
  await tester.enterText(
    find.byType(TextFormField).at(1),
    'Please pick up groceries.',
  );
  await tester.tap(find.text('Category'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Food Assistance').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('CCVO-123 feed error is localized and retry recovers', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppLanguageController();
    final repository = FakeRequestRepository();
    var failed = true;
    repository.searchHandler = (_) async {
      if (failed) {
        throw const RequestApiException(
          'private server detail',
          statusCode: 503,
        );
      }
      return [makeRequest(1)];
    };
    await tester.pumpWidget(
      AppLanguageScope(
        controller: controller,
        child: MaterialApp(
          home: HomeScreen(
            requestRepository: repository,
            locationRepository: availableHomeLocation,
            zipRepository: FakeZipRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final retry = find.text('Retry');
    await tester.scrollUntilVisible(
      retry,
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text(AppStrings('en').apiFailureMessage(ApiFailure.unavailable)),
      findsOneWidget,
    );
    expect(find.textContaining('private server detail'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await controller.select('es');
    await tester.pumpAndSettle();
    expect(
      find.text(AppStrings('es').apiFailureMessage(ApiFailure.unavailable)),
      findsOneWidget,
    );
    failed = false;
    final retrySpanish = find.text('Reintentar');
    await tester.ensureVisible(retrySpanish);
    await tester.tap(retrySpanish);
    await tester.pumpAndSettle();
    expect(repository.searchCalls, hasLength(2));
    expect(find.text('Test Request 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'Posting uses approximate GPS coordinates and refresh preserves the search location',
    (tester) async {
      tester.view.physicalSize = const Size(414, 1000);
      tester.view.devicePixelRatio = 1;

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = FakeRequestRepository();
      await loadHomeScreen(tester, repository, location: availableHomeLocation);
      expect(repository.searchedLongitudes.single, -97.521);
      expect(find.text('Current location'), findsOneWidget);

      await fillRequestForm(tester, 'Grocery pickup');
      expect(find.text('Approximate current location'), findsOneWidget);
      await tester.tap(find.text('Submit Request'));
      await tester.pumpAndSettle();

      expect(repository.searchedLongitudes.last, -97.521);
      expect(repository.requests.single.longitude, -97.52);
      expect(repository.requests.single.latitude, 35.47);

      await tester.scrollUntilVisible(
        find.text('Grocery pickup'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Grocery pickup'), findsOneWidget);

      repository.requests.clear();
      await tapRefresh(tester);

      expect(repository.searchedLongitudes.last, -97.521);
      expect(find.text('Grocery pickup', skipOffstage: false), findsNothing);
    },
  );

  testWidgets('Denied GPS requires ZIP and ZIP search preserves location', (
    tester,
  ) async {
    final repository = FakeRequestRepository();
    await loadHomeScreen(
      tester,
      repository,
      location: const FakeHomeLocation(
        ResourceLocationResult(status: ResourceLocationStatus.permissionDenied),
      ),
    );
    expect(repository.searchCalls, isEmpty);
    final field = find.byKey(const Key('home-zip'));
    final search = find.byKey(const Key('home-zip-search'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '123');
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('Enter a five-digit ZIP code.'), findsOneWidget);
    await tester.enterText(field, '32801');
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(repository.searchedLongitudes.single, -81.3774);
    await tapRefresh(tester);
    expect(repository.searchedLongitudes.last, -81.3774);
    await tester.ensureVisible(field);
    await tester.enterText(field, '00000');
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('Unable to find ZIP code. Try again.'), findsOneWidget);
    expect(repository.searchedLongitudes.last, -81.3774);
  });

  testWidgets('Home location, Help, and Events controls use Spanish', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppLanguageController();

    await tester.pumpWidget(
      AppLanguageScope(
        controller: controller,
        child: MaterialApp(
          home: HomeScreen(
            requestRepository: FakeRequestRepository(),
            locationRepository: const FakeHomeLocation(
              ResourceLocationResult(
                status: ResourceLocationStatus.permissionDenied,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await controller.select('es');
    await tester.pumpAndSettle();

    expect(find.text('Usar mi ubicación actual'), findsOneWidget);
    expect(
      find.textContaining(
        'Usa tu ubicación actual o ingresa un código postal.',
      ),
      findsWidgets,
    );
    final searchAreaLabel = find.text('Código postal');
    await tester.scrollUntilVisible(
      searchAreaLabel,
      100,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(searchAreaLabel, findsOneWidget);

    await tester.tap(find.text('Eventos'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Los eventos estarán disponibles en una próxima actualización.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Ayuda'));
    await tester.pumpAndSettle();
    expect(find.text('Ver solicitudes cercanas'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('Home screen displays Village Outreach branding', (tester) async {
    await loadHomeScreen(tester, FakeRequestRepository());

    expect(find.text('Village Outreach'), findsOneWidget);
    expect(find.text('Neighbors helping neighbors'), findsOneWidget);
    expect(find.text('Request Help'), findsOneWidget);
    expect(find.text('Offer Help'), findsOneWidget);
  });

  testWidgets('Home never exposes an access-token copy control', (
    tester,
  ) async {
    await loadHomeScreen(tester, FakeRequestRepository());

    expect(find.byTooltip('Copy JWT for API testing'), findsNothing);
    expect(find.byIcon(Icons.key_outlined), findsNothing);
  });

  testWidgets('Home screen displays nearby requests section', (tester) async {
    await loadHomeScreen(tester, FakeRequestRepository());

    expect(find.text('Nearby Requests'), findsOneWidget);
    expect(find.text('Live requests from your community'), findsOneWidget);
  });

  testWidgets('Home screen handles an empty request feed', (tester) async {
    final repository = FakeRequestRepository();
    await loadHomeScreen(tester, repository);

    expect(repository.searchCalls.single.latitude, 35.471);
    expect(repository.searchCalls.single.longitude, -97.521);
    expect(find.text('Current location'), findsOneWidget);

    final emptyState = find.textContaining('No active requests found nearby');
    await tester.scrollUntilVisible(
      emptyState,
      160,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(emptyState, findsOneWidget);
  });

  testWidgets('Home screen displays request filters', (tester) async {
    await loadHomeScreen(tester, FakeRequestRepository());

    final allCategories = find.text('All categories');
    await tester.scrollUntilVisible(
      allCategories,
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(allCategories, findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Within 10 km'),
      150,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.pumpAndSettle();

    expect(find.text('Within 10 km'), findsOneWidget);
  });

  testWidgets('Home screen displays bottom navigation', (tester) async {
    await loadHomeScreen(tester, FakeRequestRepository());

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Resources'), findsWidgets);
    expect(find.text('Help'), findsWidgets);
    expect(find.text('Events'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });

  testWidgets('Request Help opens the request creation form', (tester) async {
    await loadHomeScreen(tester, FakeRequestRepository());

    await tester.tap(find.text('Request Help'));
    await tester.pumpAndSettle();

    expect(find.text('Request title'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);

    expect(find.text('Submit Request', skipOffstage: false), findsOneWidget);
  });

  testWidgets('CCVO-113 unit switch preserves radius and seeded request IDs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preference = DistancePreference();
    final repository = FakeRequestRepository()
      ..requests.addAll([makeRequest(1), makeRequest(2)]);
    await tester.pumpWidget(
      DistancePreferenceScope(
        controller: preference,
        child: MaterialApp(
          home: HomeScreen(
            requestRepository: repository,
            locationRepository: availableHomeLocation,
            zipRepository: FakeZipRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await selectDistance(tester, 'Within 25 km');
    final before = repository.searchCalls.last;
    List<String> ids() => tester
        .widgetList<RequestCard>(find.byType(RequestCard, skipOffstage: false))
        .map((card) => card.request.id)
        .toList();
    final originalIds = ids();
    expect(originalIds, isNotEmpty);
    await preference.select(DistanceUnit.miles);
    await tester.pumpAndSettle();
    expect(find.text('Within 15.53 mi', skipOffstage: false), findsWidgets);
    await tapRefresh(tester);
    expect(repository.searchCalls.last.radiusKm, before.radiusKm);
    expect(ids(), originalIds);
    await tester.pumpWidget(const SizedBox());
    preference.dispose();
  });

  group('CCVO-123 feed data retention', () {
    testWidgets(
      'same search retains data after timeout then replaces it on retry',
      (tester) async {
        final repository = FakeRequestRepository()
          ..requests.add(makeRequest(1));
        await loadHomeScreen(tester, repository);
        repository.searchHandler = (_) async {
          throw TimeoutException('private details');
        };

        await tapRefresh(tester);
        final notice = find.text(AppStrings('en').retainedResultsNotice);
        await tester.scrollUntilVisible(
          notice,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(notice, findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Test Request 1'),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Test Request 1'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.textContaining('private details'), findsNothing);

        repository.searchHandler = (_) async => [makeRequest(2)];
        final retry = find.text('Retry');
        await tester.scrollUntilVisible(
          retry,
          -100,
          scrollable: find.byType(Scrollable).first,
        );
        // Scroll animations and layout must finish before tapping the control.
        await tester.pumpAndSettle();
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        expect(retry.hitTestable(), findsOneWidget);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(repository.searchCalls.map((call) => call.offset), [0, 0, 0]);
        expect(find.text('Test Request 1', skipOffstage: false), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Test Request 2'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Test Request 2'), findsOneWidget);
        expect(notice, findsNothing);
      },
    );

    testWidgets(
      'failed changed category cannot show results for the old category',
      (tester) async {
        final repository = FakeRequestRepository()
          ..requests.add(makeRequest(1));
        await loadHomeScreen(tester, repository);
        repository.searchHandler = (_) async {
          throw const RequestApiException('unavailable', statusCode: 503);
        };
        await selectCategory(tester, 'Transportation');
        expect(repository.searchCalls.last.category, 'TRANSPORTATION');
        expect(find.text('Test Request 1', skipOffstage: false), findsNothing);
        expect(
          find.text(
            AppStrings('en').retainedResultsNotice,
            skipOffstage: false,
          ),
          findsNothing,
        );
        final retry = find.text('Retry');
        await tester.scrollUntilVisible(
          retry,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        expect(retry, findsOneWidget);
      },
    );

    testWidgets('failed new ZIP search cannot show old location results', (
      tester,
    ) async {
      final repository = FakeRequestRepository()..requests.add(makeRequest(1));
      await loadHomeScreen(tester, repository);
      repository.searchHandler = (_) async {
        throw const RequestApiException('unavailable', statusCode: 503);
      };
      final field = find.byKey(const Key('home-zip'));
      final search = find.byKey(const Key('home-zip-search'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '32801');
      await tester.ensureVisible(search);
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(repository.searchCalls.last.longitude, -81.3774);
      expect(find.text('Test Request 1', skipOffstage: false), findsNothing);
      expect(
        find.text(AppStrings('en').retainedResultsNotice, skipOffstage: false),
        findsNothing,
      );
    });

    for (final status in [401, 403]) {
      testWidgets('HTTP $status clears previously loaded requests', (
        tester,
      ) async {
        final repository = FakeRequestRepository()
          ..requests.add(makeRequest(1));
        await loadHomeScreen(tester, repository);
        repository.searchHandler = (_) async {
          throw RequestApiException('private', statusCode: status);
        };
        await tapRefresh(tester);
        expect(find.text('Test Request 1', skipOffstage: false), findsNothing);
        expect(
          find.text(
            AppStrings('en').retainedResultsNotice,
            skipOffstage: false,
          ),
          findsNothing,
        );
        final message = find.text(
          AppStrings('en').apiFailureMessage(ApiFailure.fromStatus(status)),
        );
        await tester.scrollUntilVisible(
          message,
          160,
          scrollable: find.byType(Scrollable).first,
        );
        expect(message, findsOneWidget);
      });
    }

    testWidgets('failed page preserves offset and retry deduplicates results', (
      tester,
    ) async {
      final repository = FakeRequestRepository();
      var failPage = true;
      repository.searchHandler = (call) async {
        if (call.offset == 0) {
          return List.generate(20, (index) => makeRequest(index));
        }
        if (failPage) throw TimeoutException('page timeout');
        return [makeRequest(19), makeRequest(20), makeRequest(20)];
      };
      await loadHomeScreen(tester, repository);
      final more = find.text('Load More');
      await tester.scrollUntilVisible(
        more,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      // Scroll animations and layout must finish before tapping the control.
      await tester.pumpAndSettle();
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      expect(more.hitTestable(), findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(repository.searchCalls.last.offset, 20);
      expect(find.text('Test Request 19', skipOffstage: false), findsOneWidget);
      failPage = false;
      final retry = find.text('Retry loading more');
      await tester.scrollUntilVisible(
        retry,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Scroll animations and layout must finish before tapping the control.
      await tester.pumpAndSettle();
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(repository.searchCalls.map((call) => call.offset), [0, 20, 20]);
      expect(find.text('Test Request 19', skipOffstage: false), findsOneWidget);
      expect(find.text('Test Request 20', skipOffstage: false), findsOneWidget);
      expect(
        find.text('Retry loading more', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('failed first-page refresh blocks pagination until retry', (
      tester,
    ) async {
      final repository = FakeRequestRepository()
        ..searchHandler = (_) async => List.filled(20, makeRequest(1));
      await loadHomeScreen(tester, repository);
      repository.searchHandler = (_) async {
        throw const RequestApiException('offline', statusCode: 503);
      };
      await tapRefresh(tester);
      final notice = find.text(AppStrings('en').retainedResultsNotice);
      await tester.scrollUntilVisible(
        notice,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(notice, findsOneWidget);
      expect(find.text('Load More', skipOffstage: false), findsNothing);
      repository.searchHandler = (_) async => [makeRequest(2)];
      final retry = find.text('Retry');
      await tester.scrollUntilVisible(
        retry,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      // Scroll animations and layout must finish before tapping the control.
      await tester.pumpAndSettle();
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      expect(retry.hitTestable(), findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(repository.searchCalls.map((call) => call.offset), [0, 0, 0]);
    });

    testWidgets('same-query refresh cannot overlap another refresh', (
      tester,
    ) async {
      final repository = FakeRequestRepository()..requests.add(makeRequest(1));
      await loadHomeScreen(tester, repository);
      final pending = Completer<List<HelpRequest>>();
      repository.searchHandler = (_) => pending.future;
      final refresh = find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'Refresh nearby requests',
        skipOffstage: false,
      );
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      final callback = tester.widget<IconButton>(refresh).onPressed!;
      callback();
      callback();
      await tester.pump();
      expect(repository.searchCalls, hasLength(2));
      pending.complete([makeRequest(2)]);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Test Request 2'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Test Request 2'), findsOneWidget);
    });
  });

  group('CCVO-76 Combined Request Filters', () {
    testWidgets('Category, urgency, and distance are sent together', (
      tester,
    ) async {
      final repository = FakeRequestRepository();

      await loadHomeScreen(tester, repository);

      await selectCategory(tester, 'Food Assistance');
      await selectUrgency(tester, 'Time-sensitive');
      await selectDistance(tester, 'Within 25 km');

      final call = repository.searchCalls.last;

      expect(call.category, 'FOOD_ASSISTANCE');
      expect(call.urgency, 'time_sensitive');
      expect(call.radiusKm, 25);
      expect(call.limit, 20);
      expect(call.offset, 0);
    });

    testWidgets('Selections persist after refreshing', (tester) async {
      final repository = FakeRequestRepository();

      await loadHomeScreen(tester, repository);

      await selectCategory(tester, 'Transportation');
      await selectUrgency(tester, 'Standard');
      await selectDistance(tester, 'Within 50 km');

      await tapRefresh(tester);

      final call = repository.searchCalls.last;

      expect(call.category, 'TRANSPORTATION');
      expect(call.urgency, 'standard');
      expect(call.radiusKm, 50);

      expect(find.text('Transportation', skipOffstage: false), findsWidgets);
      expect(find.text('Standard', skipOffstage: false), findsWidgets);
      expect(find.text('Within 50 km', skipOffstage: false), findsWidgets);
    });

    testWidgets('Clear All restores default filters and reloads', (
      tester,
    ) async {
      final repository = FakeRequestRepository();

      await loadHomeScreen(tester, repository, location: availableHomeLocation);

      await selectCategory(tester, 'Childcare');
      await selectUrgency(tester, 'Time-sensitive');
      await selectDistance(tester, 'Within 100 km');

      final callsBeforeReset = repository.searchCalls.length;

      await tapClearAll(tester);

      expect(repository.searchCalls.length, callsBeforeReset + 1);

      final call = repository.searchCalls.last;

      expect(call.category, isNull);
      expect(call.urgency, isNull);
      expect(call.radiusKm, 10);
      expect(call.latitude, 35.471);
      expect(call.longitude, -97.521);
      expect(call.offset, 0);

      expect(find.byKey(const Key('clear-request-filters')), findsNothing);
    });

    testWidgets('No-match state offers recovery through Clear All', (
      tester,
    ) async {
      final repository = FakeRequestRepository();

      repository.requests.add(makeRequest(1));

      await loadHomeScreen(tester, repository);

      await selectCategory(tester, 'Transportation');

      await tester.scrollUntilVisible(
        find.textContaining('No requests match your filters'),
        150,
        scrollable: find.byType(Scrollable).first,
      );

      expect(
        find.textContaining('No requests match your filters'),
        findsOneWidget,
      );

      final clearButton = find.byKey(const Key('empty-clear-filters'));

      await tester.ensureVisible(clearButton);
      await tester.pumpAndSettle();

      await tester.tap(clearButton);
      await tester.pumpAndSettle();

      expect(repository.searchCalls.last.category, isNull);

      await tester.scrollUntilVisible(
        find.text('Test Request 1'),
        150,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Test Request 1'), findsOneWidget);
    });

    testWidgets('Load More preserves filters and uses correct offset', (
      tester,
    ) async {
      final repository = FakeRequestRepository();

      repository.searchHandler = (call) async {
        if (call.offset == 0) {
          return List.generate(
            20,
            (index) => makeRequest(
              index,
              category: 'FOOD_ASSISTANCE',
              urgency: 'time_sensitive',
            ),
          );
        }

        if (call.offset == 20) {
          return [
            makeRequest(
              20,
              category: 'FOOD_ASSISTANCE',
              urgency: 'time_sensitive',
            ),
          ];
        }

        return [];
      };

      await loadHomeScreen(tester, repository, location: availableHomeLocation);

      await selectCategory(tester, 'Food Assistance');
      await selectUrgency(tester, 'Time-sensitive');
      await selectDistance(tester, 'Within 25 km');

      final loadMore = find.text('Load More');

      await tester.scrollUntilVisible(
        loadMore,
        300,
        scrollable: find.byType(Scrollable).first,
      );

      await tester.pumpAndSettle();

      await tester.tap(loadMore);
      await tester.pumpAndSettle();

      final call = repository.searchCalls.last;

      expect(call.offset, 20);
      expect(call.limit, 20);
      expect(call.category, 'FOOD_ASSISTANCE');
      expect(call.urgency, 'time_sensitive');
      expect(call.radiusKm, 25);
      expect(call.latitude, 35.471);
      expect(call.longitude, -97.521);

      expect(find.text('Test Request 20', skipOffstage: false), findsOneWidget);
    });

    testWidgets('Older API responses cannot overwrite newer filters', (
      tester,
    ) async {
      final repository = FakeRequestRepository();

      final oldResponse = Completer<List<HelpRequest>>();
      final newResponse = Completer<List<HelpRequest>>();

      repository.searchHandler = (call) {
        if (call.category == 'FOOD_ASSISTANCE') {
          return oldResponse.future;
        }

        if (call.category == 'TRANSPORTATION') {
          return newResponse.future;
        }

        return Future.value([]);
      };

      await loadHomeScreen(tester, repository);

      // Open the category dropdown and select Food Assistance.
      final firstDropdown = categoryDropdown();

      await tester.ensureVisible(firstDropdown);
      await tester.pumpAndSettle();

      await tester.tap(firstDropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Food Assistance').last);

      // Do not pumpAndSettle while the fake API request is
      // deliberately unresolved.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.searchCalls.last.category, 'FOOD_ASSISTANCE');

      // The dropdown may have been rebuilt with a new key.
      // Find its current instance rather than reusing the old finder.
      final updatedDropdown = categoryDropdown();

      await tester.ensureVisible(updatedDropdown);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(updatedDropdown);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Transportation').last);
      await tester.pump();

      expect(repository.searchCalls.last.category, 'TRANSPORTATION');

      // The newer request finishes first.
      newResponse.complete([makeRequest(2, category: 'TRANSPORTATION')]);

      // Allow the newer response to update the Home Screen.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The older response arrives afterward.
      oldResponse.complete([makeRequest(1, category: 'FOOD_ASSISTANCE')]);

      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Test Request 2'),
        150,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Test Request 2'), findsOneWidget);

      expect(find.text('Test Request 1', skipOffstage: false), findsNothing);

      expect(repository.searchCalls.last.category, 'TRANSPORTATION');
    });
  });
}
