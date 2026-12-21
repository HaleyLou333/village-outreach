import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/requests/widgets/request_templates.dart';

void main() {
  for (final language in ['en', 'es']) {
    testWidgets('Templates are editable and protect drafts ($language)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final languageController = AppLanguageController(
        preferences: await SharedPreferences.getInstance(),
      );
      await languageController.select(language);
      final strings = AppStrings(language);
      final draft = TextEditingController();
      String category = 'FOOD_ASSISTANCE';
      await tester.pumpWidget(
        AppLanguageScope(
          controller: languageController,
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => ListView(
                  children: [
                    RequestTemplatePicker(
                      key: ValueKey(category),
                      category: category,
                      description: draft,
                      enabled: true,
                    ),
                    TextField(controller: draft),
                    TextButton(
                      onPressed: () =>
                          setState(() => category = 'TRANSPORTATION'),
                      child: const Text('Switch category'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final picker = find.byKey(const Key('request-template-picker'));
      final food = requestTemplates['FOOD_ASSISTANCE']!.first;
      final ride = requestTemplates['TRANSPORTATION']!.first;
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(food.label(strings)).last);
      await tester.pumpAndSettle();
      expect(draft.text, food.description(strings));
      await tester.enterText(find.byType(TextField), 'Custom draft');
      await tester.tap(find.text('Switch category'));
      await tester.pumpAndSettle();
      expect(draft.text, 'Custom draft');
      await tester.tap(picker);
      await tester.pumpAndSettle();
      expect(find.text(food.label(strings)), findsNothing);
      await tester.tap(find.text(ride.label(strings)).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.keepRequestDraft));
      await tester.pumpAndSettle();
      expect(draft.text, 'Custom draft');
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(ride.label(strings)).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.applyRequestTemplate));
      await tester.pumpAndSettle();
      expect(draft.text, ride.description(strings));
      await tester.enterText(find.byType(TextField), 'Edited template');
      expect(draft.text, 'Edited template');
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
      languageController.dispose();
    });
  }
}
