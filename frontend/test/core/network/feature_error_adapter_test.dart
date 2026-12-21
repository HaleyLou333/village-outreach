import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/messaging/services/message_service.dart';
import 'package:village_outreach/features/profile/profile_service.dart';
import 'package:village_outreach/features/reports/models/safety_report.dart';
import 'package:village_outreach/features/reports/services/report_service.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';

class FailingTransport implements RequestService {
  final RequestApiException failure;
  FailingTransport(this.failure);

  @override
  Future<dynamic> requestJson(
    String method,
    String path, {
    required String operation,
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async => throw failure;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const timeout = RequestApiException(
    'private diagnostic',
    kind: ApiFailure.timeout,
  );
  const connection = RequestApiException(
    'private diagnostic',
    kind: ApiFailure.connection,
  );

  for (final failure in [timeout, connection]) {
    test(
      'message load retains ${failure.failure.name} classification',
      () async {
        final repo = ApiMessageRepository(
          FailingTransport(failure),
          receiverId: 'helper',
        );
        await expectLater(
          repo.getMessages(requestId: 'r', currentUserId: 'owner'),
          throwsA(
            isA<MessageException>().having(
              (e) => e.failure,
              'category',
              failure.failure,
            ),
          ),
        );
      },
    );

    test(
      'message send retains ${failure.failure.name} classification',
      () async {
        final repo = ApiMessageRepository(
          FailingTransport(failure),
          receiverId: 'helper',
        );
        await expectLater(
          repo.sendMessage(
            requestId: 'r',
            senderId: 'owner',
            clientMessageId: 'message-key',
            body: 'Synthetic message',
          ),
          throwsA(
            isA<MessageException>().having(
              (e) => e.failure,
              'category',
              failure.failure,
            ),
          ),
        );
      },
    );

    test(
      'report adapter retains ${failure.failure.name} classification',
      () async {
        final service = ReportService(transport: FailingTransport(failure));
        await expectLater(
          service.submitReport(
            const SafetyReport(
              targetType: ReportTargetType.request,
              targetId: '4b79cf48-a7c2-4b97-9543-f4cef86ffc2f',
              reason: ReportReason.spam,
            ),
            idempotencyKey: 'test-report-key',
          ),
          throwsA(
            isA<RequestApiException>().having(
              (e) => e.failure,
              'category',
              failure.failure,
            ),
          ),
        );
      },
    );
  }

  test('profile errors participate in shared classification', () {
    expect(
      ApiFailure.fromError(
        const ProfileException('private', null, ApiFailure.connection),
      ),
      ApiFailure.connection,
    );
    expect(
      ApiFailure.fromError(const ProfileException('private', 503)),
      ApiFailure.unavailable,
    );
  });

  test('localized feature copy never exposes raw error detail', () {
    final en = AppStrings('en');
    final es = AppStrings('es');
    final known = en.apiErrorMessage(timeout, fallback: en.messagesLoadFailed);
    expect(known, en.apiFailureMessage(ApiFailure.timeout));
    expect(known, isNot(contains('private')));
    expect(
      es.apiErrorMessage(timeout),
      es.apiFailureMessage(ApiFailure.timeout),
    );
    expect(
      es.apiErrorMessage(
        StateError('database stack trace'),
        fallback: es.guideUnavailable,
      ),
      es.guideUnavailable,
    );
    expect(
      en.photoErrorMessage(StateError('private signed URL')),
      en.photoOperationFailed,
    );
    expect(
      es.photoErrorMessage(connection),
      es.apiFailureMessage(ApiFailure.connection),
    );
  });
}
