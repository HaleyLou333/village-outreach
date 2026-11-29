import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/core/accessibility/reviewed_voice_input.dart';
import 'package:village_outreach/core/localization/app_language.dart';

void main() {
  testWidgets('waits for the final Spanish transcript before review', (
    tester,
  ) async {
    const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'listen' => true,
        'locales' => ['en_US:English', 'es_MX:Español'],
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> sendSpeech(MethodCall call) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(call),
        (response) {},
      );
      await tester.pump();
    }

    Future<void> sendTranscript(String words, {required bool finalResult}) =>
        sendSpeech(
          MethodCall(
            'textRecognition',
            jsonEncode({
              'alternates': [
                {'recognizedWords': words, 'confidence': 0.8},
              ],
              'resultType': finalResult ? 2 : 0,
            }),
          ),
        );

    SharedPreferences.setMockInitialValues({});
    final controller = AppLanguageController();
    await controller.select('es');
    addTearDown(controller.dispose);
    final strings = AppStrings('es');
    String? accepted;
    await tester.pumpWidget(
      AppLanguageScope(
        controller: controller,
        child: MaterialApp(
          home: Scaffold(
            body: ReviewedVoiceInput(onAccepted: (v) => accepted = v),
          ),
        ),
      ),
    );

    await tester.tap(find.text(strings.voiceDictateDescription));
    await tester.pumpAndSettle();
    final listen = calls.singleWhere((call) => call.method == 'listen');
    expect(listen.arguments['localeId'], 'es_MX');
    await sendSpeech(const MethodCall('notifyStatus', 'listening'));
    await sendTranscript('Necesito', finalResult: false);

    await tester.tap(find.text(strings.voiceStopAndReview));
    await tester.pump();
    expect(find.text(strings.voiceReviewTitle), findsNothing);
    expect(accepted, isNull);

    await sendTranscript('Necesito ayuda con la compra', finalResult: true);
    await tester.pumpAndSettle();
    expect(find.text(strings.voiceReviewTitle), findsOneWidget);
    expect(find.text('Necesito ayuda con la compra'), findsOneWidget);
    expect(accepted, isNull);

    await tester.tap(find.text(strings.voiceAddDescription));
    await tester.pumpAndSettle();
    expect(accepted, 'Necesito ayuda con la compra');
  });
}
