import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/requests/widgets/emergency_guidance.dart';

void main() {
  test('Local matching recognizes bilingual fixtures and routine requests', () {
    expect(containsEmergencyLanguage('I cannot breathe'), isTrue);
    expect(containsEmergencyLanguage('Tengo dificultad para respirar'), isTrue);
    expect(containsEmergencyLanguage('Necesito ayuda con alimentos'), isFalse);
    expect(containsEmergencyLanguage('Need groceries and a ride'), isFalse);
  });

  for (final language in ['en', 'es']) {
    testWidgets(
      'Offline guidance preserves draft and manual controls ($language)',
      (tester) async {
        final title = TextEditingController(text: 'Help');
        final description = TextEditingController();
        SharedPreferences.setMockInitialValues({});
        final controller = AppLanguageController(
          preferences: await SharedPreferences.getInstance(),
        );
        await controller.select(language);
        final strings = AppStrings(language);
        var submitted = false;
        await tester.pumpWidget(
          AppLanguageScope(
            controller: controller,
            child: MaterialApp(
              home: Scaffold(
                body: ListView(
                  children: [
                    TextField(controller: description),
                    EmergencyGuidance(title: title, description: description),
                    ElevatedButton(
                      onPressed: () => submitted = true,
                      child: Text(strings.submitRequest),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.enterText(find.byType(TextField), 'Need groceries');
        await tester.pumpAndSettle();
        expect(find.text(strings.emergencyGuidanceTitle), findsNothing);
        final fixture = language == 'en'
            ? 'I cannot breathe'
            : 'No puedo respirar';
        await tester.enterText(find.byType(TextField), fixture);
        await tester.pumpAndSettle();
        expect(find.text(strings.emergencyGuidanceTitle), findsOneWidget);
        expect(find.text(strings.emergencyGuidanceBody), findsOneWidget);
        await tester.tap(find.text(strings.dismissEmergencyGuidance));
        await tester.pumpAndSettle();
        expect(find.text(strings.emergencyGuidanceTitle), findsNothing);
        expect(description.text, fixture);
        expect(title.text, 'Help');
        await tester.tap(find.text(strings.submitRequest));
        expect(submitted, isTrue);
        title.text = 'Emergency';
        await tester.pumpAndSettle();
        expect(find.text(strings.emergencyGuidanceTitle), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        title.dispose();
        description.dispose();
        controller.dispose();
      },
    );
  }
}
