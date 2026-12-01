import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/features/requests/suggestions/ai_suggestions.dart';
import 'package:village_outreach/features/requests/suggestions/ai_suggestion_panel.dart';

class FakeSuggestions implements AiSuggestionRepository {
  final bool fail;
  FakeSuggestions({this.fail = false});
  @override
  Future<AiSuggestions> suggest(String text) async {
    if (fail) {
      throw StateError('offline');
    }
    return const AiSuggestions(
      category: 'FOOD_ASSISTANCE',
      urgency: 'standard',
    );
  }
}

void main() {
  test('Placeholder and unknown values are not suggestions', () {
    expect(
      AiSuggestions.fromJson({
        'category': 'PENDING',
        'priority_hint': 'NO_HINT',
      }).available,
      isFalse,
    );
    expect(AiSuggestions.fromJson(null).available, isFalse);
  });
  test('Supported values are parsed', () {
    final result = AiSuggestions.fromJson({
      'category': 'FOOD_ASSISTANCE',
      'priority_hint': 'TIME_SENSITIVE',
    });
    expect(result.category, 'FOOD_ASSISTANCE');
    expect(result.urgency, 'time_sensitive');
  });
  testWidgets('Suggestions require explicit acceptance and clear on edit', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Need groceries');
    String? category;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiSuggestionPanel(
            repository: FakeSuggestions(),
            description: controller,
            onCategory: (value) => category = value,
            onUrgency: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Get suggestions'));
    await tester.pumpAndSettle();
    expect(category, isNull);
    await tester.tap(find.text('Use suggested category'));
    expect(category, 'FOOD_ASSISTANCE');
    controller.text = 'Changed description';
    await tester.pumpAndSettle();
    expect(find.text('Use suggested category'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets('Unavailable provider preserves description', (tester) async {
    final controller = TextEditingController(text: 'Need groceries');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiSuggestionPanel(
            repository: FakeSuggestions(fail: true),
            description: controller,
            onCategory: (_) => fail('Unexpected category'),
            onUrgency: (_) => fail('Unexpected urgency'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Get suggestions'));
    await tester.pumpAndSettle();
    expect(
      find.text('Suggestions unavailable. Continue manually or try again.'),
      findsOneWidget,
    );
    expect(controller.text, 'Need groceries');
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
