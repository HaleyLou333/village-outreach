import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';
import 'package:village_outreach/features/messaging/models/private_message.dart';
import 'package:village_outreach/features/messaging/screens/private_conversation_screen.dart';
import 'package:village_outreach/features/messaging/services/message_service.dart';

class ForwardMessageRepository extends MockMessageRepository {
  bool denyNextPage = false;

  @override
  Future<MessagePage> getMessages({
    required String requestId,
    required String currentUserId,
    String? cursor,
    int limit = 20,
  }) async {
    if (denyNextPage) {
      throw const MessageException('Access denied', statusCode: 403);
    }
    final all = (await super.getMessages(
      requestId: requestId,
      currentUserId: currentUserId,
      limit: 100,
    )).messages;
    final offset = int.tryParse(cursor ?? '') ?? 0;
    final messages = all.skip(offset).take(limit).toList();
    final end = offset + messages.length;
    return MessagePage(
      messages: messages,
      nextCursor: end < all.length ? '$end' : null,
      refreshCursor: '$end',
    );
  }
}

class RetryMessageRepository extends MockMessageRepository {
  final attemptedKeys = <String>[];
  @override
  Future<PrivateMessage> sendMessage({
    required String requestId,
    required String senderId,
    required String clientMessageId,
    required String body,
  }) async {
    attemptedKeys.add(clientMessageId);
    if (attemptedKeys.length == 1) {
      throw const MessageException(
        'private backend text',
        kind: ApiFailure.timeout,
      );
    }
    return super.sendMessage(
      requestId: requestId,
      senderId: senderId,
      clientMessageId: clientMessageId,
      body: body,
    );
  }
}

void main() {
  late MockMessageRepository repository;

  setUp(() {
    repository = MockMessageRepository()
      ..configureConversation(
        requestId: 'request-1',
        requesterId: 'owner-1',
        acceptedHelperId: 'helper-1',
      );
  });

  Widget screen({
    String userId = 'owner-1',
    bool isClosed = false,
    int pageSize = 20,
  }) {
    return MaterialApp(
      home: PrivateConversationScreen(
        requestId: 'request-1',
        currentUserId: userId,
        repository: repository,
        isClosed: isClosed,
        pageSize: pageSize,
      ),
    );
  }

  testWidgets('owner can send a message', (tester) async {
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('message-input')),
      'Hello helper',
    );
    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pumpAndSettle();
    expect(find.text('Hello helper'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    final page = await repository.getMessages(
      requestId: 'request-1',
      currentUserId: 'owner-1',
    );
    expect(page.messages.length, 1);
  });

  testWidgets('CCVO-123 timed-out message retains draft and key on retry', (
    tester,
  ) async {
    final retryRepo = RetryMessageRepository()
      ..configureConversation(
        requestId: 'request-1',
        requesterId: 'owner-1',
        acceptedHelperId: 'helper-1',
      );
    repository = retryRepo;
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('message-input')),
      'Test draft',
    );
    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pumpAndSettle();

    expect(
      find.text(AppStrings('en').apiFailureMessage(ApiFailure.timeout)),
      findsOneWidget,
    );
    expect(find.textContaining('private backend text'), findsNothing);
    expect(find.text('Test draft'), findsOneWidget);
    expect(retryRepo.attemptedKeys, hasLength(1));

    await tester.tap(
      find.byKey(Key('retry-${retryRepo.attemptedKeys.single}')),
    );
    await tester.pumpAndSettle();

    expect(retryRepo.attemptedKeys, hasLength(2));
    expect(retryRepo.attemptedKeys.first, retryRepo.attemptedKeys.last);
    expect(find.text('Test draft'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    expect(find.byKey(const Key('message-error')), findsNothing);
  });

  testWidgets('unauthorized helper cannot read or send', (tester) async {
    await tester.pumpWidget(screen(userId: 'stranger-1'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('access-denied')), findsOneWidget);
    expect(find.byKey(const Key('message-input')), findsNothing);
  });

  testWidgets('closed conversation displays history without composer', (
    tester,
  ) async {
    await repository.sendMessage(
      requestId: 'request-1',
      senderId: 'owner-1',
      clientMessageId: 'c1',
      body: 'Previous message',
    );
    repository.setClosed('request-1', true);
    await tester.pumpWidget(screen(isClosed: true));
    await tester.pumpAndSettle();
    expect(find.text('Previous message'), findsOneWidget);
    expect(find.byKey(const Key('closed-banner')), findsOneWidget);
    expect(find.byKey(const Key('message-input')), findsNothing);
  });

  testWidgets('older messages load with pagination', (tester) async {
    for (var i = 0; i < 3; i++) {
      await repository.sendMessage(
        requestId: 'request-1',
        senderId: 'owner-1',
        clientMessageId: 'c$i',
        body: 'Message $i',
      );
    }
    await tester.pumpWidget(screen(pageSize: 2));
    await tester.pumpAndSettle();
    expect(find.text('Message 0'), findsNothing);
    await tester.tap(find.byKey(const Key('load-older')));
    await tester.pumpAndSettle();
    expect(find.text('Message 0'), findsOneWidget);
    expect(find.byKey(const Key('load-older')), findsNothing);
  });

  testWidgets(
    'Refresh advances through ascending history and retains earlier messages',
    (tester) async {
      final forward = ForwardMessageRepository()
        ..configureConversation(
          requestId: 'request-1',
          requesterId: 'owner-1',
          acceptedHelperId: 'helper-1',
        );
      repository = forward;
      for (var i = 0; i < 3; i++) {
        await repository.sendMessage(
          requestId: 'request-1',
          senderId: 'helper-1',
          clientMessageId: 'forward-$i',
          body: 'Reply $i',
        );
      }
      await tester.pumpWidget(screen(pageSize: 1));
      await tester.pumpAndSettle();
      expect(find.text('Reply 0'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh messages'));
      await tester.pumpAndSettle();
      expect(find.text('Reply 0'), findsOneWidget);
      expect(find.text('Reply 1'), findsOneWidget);
      forward.denyNextPage = true;
      await tester.tap(find.byKey(const Key('load-older')));
      await tester.pumpAndSettle();
      expect(find.text('Reply 0'), findsNothing);
      expect(find.text('Reply 1'), findsNothing);
      expect(find.byKey(const Key('message-input')), findsNothing);
      expect(find.byKey(const Key('access-denied')), findsOneWidget);
    },
  );
}
