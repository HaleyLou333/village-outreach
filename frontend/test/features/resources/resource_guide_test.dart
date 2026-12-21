import 'package:flutter/material.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/features/resources/models/resource_guide.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';
import 'package:village_outreach/features/resources/screens/resource_guide_screen.dart';
import 'package:village_outreach/features/resources/services/resource_guide_service.dart';

class FakeGuides implements ResourceGuideRepository {
  final List<ResourceGuide> guides;
  FakeGuides(this.guides);
  Object? failure;
  final List<int> offsets = [];
  @override
  Future<List<ResourceGuide>> list({
    String? area,
    String? category,
    int limit = 20,
    int offset = 0,
  }) async {
    offsets.add(offset);
    if (failure != null) throw failure!;
    return guides
        .where(
          (g) =>
              (area == null ||
                  area.isEmpty ||
                  g.area.toLowerCase() == area.toLowerCase()) &&
              (category == null || category.isEmpty || g.category == category),
        )
        .skip(offset)
        .take(limit)
        .toList();
  }

  @override
  Future<ResourceGuide> detail(String id) async =>
      guides.firstWhere((g) => g.id == id);
}

void main() {
  group('CCVO-123 guide recovery', () {
    ResourceGuide guide(String id) => ResourceGuide(
      id: id,
      title: 'Library guide $id',
      category: 'library',
      area: 'Phoenix',
      sourceUrl: 'https://example.org',
      reviewedAt: DateTime.utc(2026, 11, 1),
    );

    testWidgets('refresh retains guides and shows live Spanish recovery copy', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final language = AppLanguageController();
      final repository = FakeGuides([guide('1')]);
      await tester.pumpWidget(
        AppLanguageScope(
          controller: language,
          child: MaterialApp(home: ResourceGuideScreen(repository: repository)),
        ),
      );
      await tester.pumpAndSettle();
      repository.failure = const RequestApiException(
        'private',
        statusCode: 503,
      );
      await tester.tap(find.text('Search guides'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings('en').retainedResultsNotice), findsOneWidget);
      expect(find.text('Library guide 1', skipOffstage: false), findsOneWidget);
      await language.select('es');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings('es').retainedResultsNotice), findsOneWidget);
      expect(
        find.text(AppStrings('es').apiFailureMessage(ApiFailure.unavailable)),
        findsOneWidget,
      );
      expect(find.textContaining('private'), findsNothing);

      repository.failure = null;
      repository.guides
        ..clear()
        ..add(guide('2'));
      final retry = find.text('Reintentar');
      await tester.scrollUntilVisible(
        retry,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(repository.offsets, [0, 0, 0]);
      expect(find.text('Library guide 1', skipOffstage: false), findsNothing);
      expect(find.text('Library guide 2'), findsOneWidget);
      expect(find.text(AppStrings('es').retainedResultsNotice), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      language.dispose();
    });

    testWidgets(
      'changed guide filters cannot show previous results on failure',
      (tester) async {
        final repository = FakeGuides([guide('1')]);
        await tester.pumpWidget(
          MaterialApp(home: ResourceGuideScreen(repository: repository)),
        );
        await tester.pumpAndSettle();
        repository.failure = const RequestApiException(
          'offline',
          kind: ApiFailure.connection,
        );
        await tester.enterText(find.byType(TextField).first, 'Orlando');
        await tester.tap(find.text('Search guides'));
        await tester.pumpAndSettle();
        expect(find.text('Library guide 1', skipOffstage: false), findsNothing);
        expect(find.text(AppStrings('en').retainedResultsNotice), findsNothing);
        expect(find.text('Retry'), findsOneWidget);
      },
    );

    testWidgets('retry of guide pagination uses raw offset after duplicates', (
      tester,
    ) async {
      final repository = FakeGuides([
        ...List.filled(20, guide('1')),
        guide('2'),
      ]);
      await tester.pumpWidget(
        MaterialApp(home: ResourceGuideScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      final more = find.text('Load more');
      await tester.scrollUntilVisible(
        more,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      repository.failure = const RequestApiException(
        'timeout',
        kind: ApiFailure.timeout,
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(repository.offsets, [0, 20]);
      expect(find.text('Library guide 1', skipOffstage: false), findsOneWidget);

      repository.failure = null;
      final retry = find.text('Retry');
      await tester.scrollUntilVisible(
        retry,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(repository.offsets, [0, 20, 20]);
      expect(find.text('Library guide 1', skipOffstage: false), findsOneWidget);
      expect(find.text('Library guide 2', skipOffstage: false), findsOneWidget);
    });
  });

  test('resource guide labels support English and Spanish', () {
    expect(AppStrings('en').guideBrowse, 'Resource guides');
    expect(AppStrings('es').guideBrowse, 'Guías de recursos');
    expect(AppStrings('es').guideOpenSource, 'Abrir fuente');
  });

  testWidgets('detail failure offers retry', (tester) async {
    final repository = _FailingDetailRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: ResourceGuideDetailScreen(id: 'missing', repository: repository),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.text(AppStrings('en').apiFailureMessage(ApiFailure.timeout)),
      findsOneWidget,
    );
    expect(find.textContaining('private detail'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repository.calls, 2);
    expect(find.text('Recovered guide'), findsOneWidget);
  });

  test('guide parses the published API shape', () {
    final guide = ResourceGuide.fromJson({
      'id': 'guide-1',
      'title': 'Food support',
      'category': 'food_assistance',
      'area': 'Phoenix',
      'source_url': 'https://example.org',
      'reviewed_at': '2026-11-01T12:00:00Z',
      'body': 'Ask for help',
    });
    expect(guide.body, 'Ask for help');
    expect(guide.reviewedAt.isUtc, isTrue);
  });

  testWidgets('empty published list offers return to resources', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ResourceGuideScreen(repository: FakeGuides([]))),
    );
    await tester.pumpAndSettle();
    expect(find.text('No published guides match your search.'), findsOneWidget);
    expect(find.text('Return to resource search'), findsOneWidget);
  });

  testWidgets('opens a published guide and shows source metadata', (
    tester,
  ) async {
    final guide = ResourceGuide(
      id: '1',
      title: 'Food support',
      category: 'food_assistance',
      area: 'Phoenix',
      sourceUrl: 'https://example.org',
      reviewedAt: DateTime.utc(2026, 11, 1),
      body: 'Find food nearby.',
    );
    await tester.pumpWidget(
      MaterialApp(home: ResourceGuideScreen(repository: FakeGuides([guide]))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food support'));
    await tester.pumpAndSettle();
    expect(find.text('Find food nearby.'), findsOneWidget);
    expect(find.text('Source reviewed: 2026-11-01'), findsOneWidget);
  });

  testWidgets('Load more uses the submitted filters until the next search', (
    tester,
  ) async {
    final guides = [
      for (var i = 1; i <= 21; i++)
        ResourceGuide(
          id: '$i',
          title: 'Phoenix guide $i',
          category: 'food_assistance',
          area: 'Phoenix',
          sourceUrl: 'https://example.org',
          reviewedAt: DateTime.utc(2026, 11, 1),
        ),
      ResourceGuide(
        id: 'mesa',
        title: 'Mesa library',
        category: 'library',
        area: 'Mesa',
        sourceUrl: 'https://example.org',
        reviewedAt: DateTime.utc(2026, 11, 1),
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(home: ResourceGuideScreen(repository: FakeGuides(guides))),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    final search = find.widgetWithText(FilledButton, 'Search guides');
    await tester.enterText(fields.at(0), ' Phoenix ');
    await tester.enterText(fields.at(1), ' FOOD_ASSISTANCE ');
    await tester.tap(search);
    await tester.pumpAndSettle();

    await tester.enterText(fields.at(0), 'Mesa');
    await tester.enterText(fields.at(1), 'library');
    final loadMore = find.widgetWithText(OutlinedButton, 'Load more');
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(loadMore, 250, scrollable: scrollable);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('Phoenix guide 21'), findsOneWidget);

    await tester.scrollUntilVisible(search, -250, scrollable: scrollable);
    await tester.tap(search);
    await tester.pumpAndSettle();

    expect(find.text('Mesa library'), findsOneWidget);
    expect(find.text('Phoenix guide 1'), findsNothing);
  });
}

class _FailingDetailRepository implements ResourceGuideRepository {
  int calls = 0;
  @override
  Future<ResourceGuide> detail(String id) async {
    calls++;
    if (calls == 1) {
      throw const RequestApiException(
        'private detail',
        kind: ApiFailure.timeout,
      );
    }
    return ResourceGuide(
      id: 'missing',
      title: 'Recovered guide',
      category: 'library',
      area: 'Phoenix',
      sourceUrl: 'https://example.org',
      reviewedAt: DateTime.utc(2026, 11, 1),
    );
  }

  @override
  Future<List<ResourceGuide>> list({
    String? area,
    String? category,
    int limit = 20,
    int offset = 0,
  }) async => [];
}
