import 'package:flutter/material.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/features/resources/models/resource_guide.dart';
import 'package:village_outreach/features/resources/screens/resource_guide_screen.dart';
import 'package:village_outreach/features/resources/services/resource_guide_service.dart';

class FakeGuides implements ResourceGuideRepository {
  final List<ResourceGuide> guides;
  FakeGuides(this.guides);
  @override
  Future<List<ResourceGuide>> list({
    String? area,
    String? category,
    int limit = 20,
    int offset = 0,
  }) async => guides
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
  @override
  Future<ResourceGuide> detail(String id) async =>
      guides.firstWhere((g) => g.id == id);
}

void main() {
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
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repository.calls, 2);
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
    throw StateError('Unavailable');
  }

  @override
  Future<List<ResourceGuide>> list({
    String? area,
    String? category,
    int limit = 20,
    int offset = 0,
  }) async => [];
}
