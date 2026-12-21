import 'dart:collection';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:village_outreach/features/messaging/services/message_service.dart';
import 'package:village_outreach/features/notifications/models/app_notification.dart';
import 'package:village_outreach/features/notifications/services/notification_service.dart';
import 'package:village_outreach/features/offers/models/help_offer.dart';
import 'package:village_outreach/features/offers/services/offer_service.dart';
import 'package:village_outreach/features/profile/profile_service.dart';
import 'package:village_outreach/features/requests/models/help_request.dart';
import 'package:village_outreach/features/requests/ratings/request_rating_repository.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_schedule_repository.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_schedule_time.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_window.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';

const _requesterId = '10000000-0000-4000-8000-000000000001';
const _helperId = '10000000-0000-4000-8000-000000000002';
const _outsiderId = '10000000-0000-4000-8000-000000000003';
const _requestId = '20000000-0000-4000-8000-000000000001';
const _offerId = '30000000-0000-4000-8000-000000000001';
const _windowId = '40000000-0000-4000-8000-000000000001';
const _requesterNotice = '50000000-0000-4000-8000-000000000001';
const _helperNotice = '50000000-0000-4000-8000-000000000002';
const _messageNotice = '50000000-0000-4000-8000-000000000003';
const _messageId = '60000000-0000-4000-8000-000000000001';
const _replyId = '60000000-0000-4000-8000-000000000002';
const _createdAt = '2026-12-20T15:00:00Z';
const _baseUrl = 'https://api.example.invalid';

const _data = <String, dynamic>{
  'title': 'QA125 synthetic grocery request',
  'description': 'Synthetic development fixture. Do not fulfill.',
  'category': 'FOOD_ASSISTANCE',
  'urgency': 'time_sensitive',
  'latitude': 33.45,
  'longitude': -112.07,
  'area': 'Phoenix QA',
};
const _page = {'limit': '20', 'offset': '0'};
const _offerPage = {'limit': '100', 'offset': '0'};
const _inbox = {..._page, 'include_coordination_events': 'true'};
const _offerText = 'Synthetic helper offer. No real assistance requested.';
const _message = 'Synthetic scheduling coordination.';
const _reply = 'Synthetic confirmation reply.';

Map<String, dynamic> _request({String status = 'active', bool feed = false}) =>
    {
      ..._data,
      'id': _requestId,
      'requester_id': _requesterId,
      'status': status,
      'created_at': _createdAt,
      'updated_at': _createdAt,
      if (feed) 'distance_km': 6.7,
    };

Map<String, dynamic> _offer({String status = 'pending'}) => {
  'id': _offerId,
  'request_id': _requestId,
  'helper_id': _helperId,
  'message': _offerText,
  'status': status,
  'created_at': _createdAt,
};

Map<String, dynamic> _notice(String id, String type, {bool read = false}) => {
  'id': id,
  'request_id': _requestId,
  'type': type,
  'created_at': _createdAt,
  'read_at': read ? '2026-12-20T15:01:00Z' : null,
};

Map<String, dynamic> _messageRow({
  required String id,
  required String sender,
  required String receiver,
  required String body,
}) => {
  'id': id,
  'request_id': _requestId,
  'sender_id': sender,
  'receiver_id': receiver,
  'body': body,
  'created_at': _createdAt,
};

Map<String, String> _feedQuery({
  String? category,
  String? urgency,
  double radiusKm = 10,
}) => {
  ..._page,
  'latitude': '33.39',
  'longitude': '-112.07',
  'radius_km': radiusKm.toString(),
  'category': ?category,
  'urgency': ?urgency,
};

Map<String, int?> _rating(int? submitted, int? received) => {
  'submitted_score': submitted,
  'received_score': received,
};

const _denied = {'detail': 'Restricted operation.'};
const _closed = {'detail': 'Request is closed.'};

class _Call {
  const _Call({
    required this.token,
    required this.method,
    required this.path,
    required this.response,
    required this.status,
    required this.query,
    this.body,
    this.idempotencyKey,
    this.generatedKey = false,
  });

  final String token, method, path;
  final Object response;
  final int status;
  final Map<String, String> query;
  final Map<String, dynamic>? body;
  final String? idempotencyKey;
  final bool generatedKey;
}

/// Scripted HTTP contracts, not a substitute for the actual FastAPI database
/// rules. Every call must consume the next expected role, method, path,
/// payload and response. Unexpected requests fail the regression.
class _Script {
  final _pending = Queue<_Call>();

  void enqueue(
    _Account actor,
    String method,
    String path,
    Object response, {
    int status = 200,
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
    String? idempotencyKey,
    bool generatedKey = false,
  }) {
    _pending.add(
      _Call(
        token: actor.token,
        method: method,
        path: path,
        response: response,
        status: status,
        query: query,
        body: body,
        idempotencyKey: idempotencyKey,
        generatedKey: generatedKey,
      ),
    );
  }

  Future<http.Response> handle(http.Request request) async {
    expect(
      _pending,
      isNotEmpty,
      reason: 'Unexpected API call: ${request.url.path}',
    );
    final call = _pending.removeFirst();
    expect(request.method, call.method);
    expect(request.url.path, call.path);
    expect(request.url.queryParameters, call.query);
    String? header(String name) {
      for (final entry in request.headers.entries) {
        if (entry.key.toLowerCase() == name.toLowerCase()) {
          return entry.value;
        }
      }
      return null;
    }

    expect(header('authorization'), 'Bearer ${call.token}');
    if (call.body == null) {
      expect(request.body, isEmpty);
    } else {
      expect(jsonDecode(request.body), call.body);
    }
    if (call.generatedKey) {
      expect(header('idempotency-key'), matches(r'^[A-Za-z0-9._:-]{8,128}$'));
    } else {
      expect(header('idempotency-key'), call.idempotencyKey);
    }
    return http.Response(
      jsonEncode(call.response),
      call.status,
      headers: {'content-type': 'application/json'},
    );
  }

  void verifyComplete() =>
      expect(_pending, isEmpty, reason: 'Unconsumed API calls');
}

class _Account {
  _Account(this.id, this.token, this.requests, this.profile);
  final String id, token;
  final RequestService requests;
  final ProfileService profile;
  late final offers = ApiOfferRepository(requests);
  late final schedule = ApiAssistanceScheduleRepository(requests);
  late final ratings = ApiRequestRatingRepository(requests);
  late final notifications = NotificationService(transport: requests);

  ApiMessageRepository messagesTo(String receiver) =>
      ApiMessageRepository(requests, receiverId: receiver);
}

/// Two or three independent, synthetic SDK sessions. Their auth IDs differ
/// from application profile IDs, matching the production architecture.
Future<_Account> _signIn(_Script script, String id, int actor) async {
  final authId = '70000000-0000-4000-8000-00000000000$actor';
  final expiry =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token =
      '${part({'alg': 'HS256'})}.${part({'exp': expiry, 'sub': authId})}.test';
  final supabase = SupabaseClient(
    'https://example.supabase.co',
    'synthetic-test-key',
    httpClient: MockClient(
      (_) async => http.Response(
        jsonEncode({
          'access_token': token,
          'token_type': 'bearer',
          'refresh_token': 'synthetic-refresh-$actor',
          'expires_in': 3600,
          'user': {
            'id': authId,
            'aud': 'authenticated',
            'email': 'qa$actor@example.invalid',
            'app_metadata': {},
            'user_metadata': {},
            'created_at': _createdAt,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ),
    authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(supabase.dispose);
  await supabase.auth.signInWithPassword(
    email: 'qa$actor@example.invalid',
    password: 'synthetic-test-password',
  );
  final apiClient = MockClient(script.handle);
  final requests = RequestService(
    supabase: supabase,
    httpClient: apiClient,
    baseUrl: _baseUrl,
  );
  final profile = ProfileService(
    supabase: supabase,
    httpClient: MockClient(script.handle),
    baseUrl: _baseUrl,
  );
  addTearDown(apiClient.close);
  addTearDown(requests.dispose);
  addTearDown(profile.dispose);
  final account = _Account(id, token, requests, profile);
  script.enqueue(account, 'GET', '/users/me', {
    'id': id,
    'email': 'qa$actor@example.invalid',
    'display_name': 'QA actor $actor',
    'role': 'user',
    'status': 'active',
    'locale': 'en',
    'notifications_enabled': true,
    'created_at': _createdAt,
    'updated_at': _createdAt,
  });
  final loaded = await profile.getProfile();
  expect(loaded.id, account.id);
  expect(loaded.id, isNot(authId));
  return account;
}

Future<HelpRequest> _create(_Script script, _Account owner) async {
  script.enqueue(
    owner,
    'POST',
    '/requests',
    _request(),
    status: 201,
    body: _data,
    idempotencyKey: 'qa125-create-1',
  );
  final created = await owner.requests.createRequest(
    data: _data,
    idempotencyKey: 'qa125-create-1',
  );
  expect(created.requesterId, owner.id);
  expect(created.isActive, isTrue);
  expect(created.title, _data['title']);
  return created;
}

Future<List<HelpRequest>> _nearby(
  _Account actor, {
  String? category,
  String? urgency,
  double radiusKm = 10,
}) => actor.requests.getNearbyRequests(
  latitude: 33.39,
  longitude: -112.07,
  radiusKm: radiusKm,
  category: category,
  urgency: urgency,
);

Future<HelpOffer> _submitOffer(
  _Script script,
  _Account owner,
  _Account helper,
  String requestId,
) async {
  script.enqueue(
    helper,
    'POST',
    '/offers',
    _offer(),
    status: 201,
    body: {'request_id': requestId, 'message': _offerText},
    generatedKey: true,
  );
  final offer = await helper.offers.submitOffer(
    requestId: requestId,
    requestOwnerId: owner.id,
    helperId: helper.id,
    message: _offerText,
  );
  expect(offer.requestId, requestId);
  expect(offer.helperId, helper.id);
  expect(offer.status, OfferStatus.pending);
  return offer;
}

Future<void> _accept(_Script script, _Account owner, HelpOffer offer) async {
  script.enqueue(owner, 'GET', '/requests/${offer.requestId}/offers', [
    {..._offer(), 'helper_display_name': 'QA Helper'},
  ], query: _offerPage);
  final listed = await owner.offers.getRequestOffers(
    requestId: offer.requestId,
    requesterId: owner.id,
    requestOwnerId: owner.id,
  );
  expect(listed.single.id, offer.id);
  script.enqueue(
    owner,
    'POST',
    '/offers/${listed.single.id}/accept',
    _offer(status: 'accepted'),
  );
  final accepted = await owner.offers.acceptOffer(
    requestId: offer.requestId,
    offerId: listed.single.id,
    requesterId: owner.id,
    requestOwnerId: owner.id,
  );
  expect(accepted.status, OfferStatus.accepted);
}

Future<void> _openNotice(
  _Script script,
  _Account actor,
  String id,
  String type,
  AppNotificationType expected,
) async {
  script.enqueue(actor, 'GET', '/notifications', [
    _notice(id, type),
  ], query: _inbox);
  final inbox = await actor.notifications.getNotifications();
  final notice = inbox.single;
  expect(notice.type, expected);
  expect(notice.isUnread, isTrue);
  // The notification's decoded request ID is used by the details route.
  script.enqueue(actor, 'GET', '/requests/${notice.requestId}', _request());
  expect(
    (await actor.requests.getRequestDetail(notice.requestId)).id,
    _requestId,
  );
  script.enqueue(
    actor,
    'PATCH',
    '/notifications/${notice.id}/read',
    _notice(id, type, read: true),
  );
  expect((await actor.notifications.markAsRead(notice.id)).isRead, isTrue);
}

Matcher _failure(ApiFailure failure) => isA<RequestApiException>().having(
  (error) => error.failure,
  'failure',
  failure,
);

void main() {
  test(
    'CCVO-125 successful requester/helper lifecycle uses linked contract IDs',
    () async {
      final script = _Script();
      addTearDown(script.verifyComplete);
      final owner = await _signIn(script, _requesterId, 1);
      final helper = await _signIn(script, _helperId, 2);

      script.enqueue(owner, 'GET', '/users/${owner.id}/participation', {
        'completed_assistance_count': 2,
      });
      final ownerBefore = await owner.profile.getParticipation(owner.id);
      script.enqueue(helper, 'GET', '/users/${helper.id}/participation', {
        'completed_assistance_count': 7,
      });
      final helperBefore = await helper.profile.getParticipation(helper.id);

      final created = await _create(script, owner);
      // Matching and nonmatching filters both use the authenticated feed.
      script.enqueue(
        helper,
        'GET',
        '/requests',
        [_request(feed: true)],
        query: _feedQuery(
          category: 'FOOD_ASSISTANCE',
          urgency: 'time_sensitive',
        ),
      );
      final discovered = await _nearby(
        helper,
        category: 'FOOD_ASSISTANCE',
        urgency: 'time_sensitive',
      );
      expect(discovered.single.id, created.id);
      expect(discovered.single.distanceKm, 6.7);
      script.enqueue(
        helper,
        'GET',
        '/requests',
        [],
        query: _feedQuery(
          category: 'TRANSPORTATION',
          urgency: 'time_sensitive',
        ),
      );
      expect(
        await _nearby(
          helper,
          category: 'TRANSPORTATION',
          urgency: 'time_sensitive',
        ),
        isEmpty,
      );
      script.enqueue(
        helper,
        'GET',
        '/requests',
        [],
        query: _feedQuery(category: 'FOOD_ASSISTANCE', urgency: 'standard'),
      );
      expect(
        await _nearby(helper, category: 'FOOD_ASSISTANCE', urgency: 'standard'),
        isEmpty,
      );
      script.enqueue(
        helper,
        'GET',
        '/requests',
        [],
        query: _feedQuery(
          category: 'FOOD_ASSISTANCE',
          urgency: 'time_sensitive',
          radiusKm: 5,
        ),
      );
      expect(
        await _nearby(
          helper,
          category: 'FOOD_ASSISTANCE',
          urgency: 'time_sensitive',
          radiusKm: 5,
        ),
        isEmpty,
      );

      final offer = await _submitOffer(
        script,
        owner,
        helper,
        discovered.single.id,
      );
      await _openNotice(
        script,
        owner,
        _requesterNotice,
        'offer_received',
        AppNotificationType.offerReceived,
      );
      await _accept(script, owner, offer);
      await _openNotice(
        script,
        helper,
        _helperNotice,
        'offer_accepted',
        AppNotificationType.offerAccepted,
      );
      script.enqueue(helper, 'GET', '/requests/${created.id}/offers', [
        _offer(status: 'accepted'),
      ], query: _offerPage);
      expect(
        (await helper.offers.getMyOffer(
          requestId: created.id,
          helperId: helper.id,
        ))?.status,
        OfferStatus.accepted,
      );

      final fromOwner = owner.messagesTo(helper.id);
      final fromHelper = helper.messagesTo(owner.id);
      final sent = _messageRow(
        id: _messageId,
        sender: owner.id,
        receiver: helper.id,
        body: _message,
      );
      final reply = _messageRow(
        id: _replyId,
        sender: helper.id,
        receiver: owner.id,
        body: _reply,
      );
      script.enqueue(
        owner,
        'POST',
        '/messages',
        sent,
        status: 201,
        body: {
          'request_id': created.id,
          'receiver_id': helper.id,
          'body': _message,
        },
        idempotencyKey: 'qa125-message-1',
      );
      final saved = await fromOwner.sendMessage(
        requestId: created.id,
        senderId: owner.id,
        clientMessageId: 'qa125-message-1',
        body: _message,
      );
      expect(saved.senderId, owner.id);
      await _openNotice(
        script,
        helper,
        _messageNotice,
        'message_received',
        AppNotificationType.messageReceived,
      );
      script.enqueue(helper, 'GET', '/requests/${created.id}/messages', [
        sent,
      ], query: _page);
      expect(
        (await fromHelper.getMessages(
          requestId: created.id,
          currentUserId: helper.id,
        )).messages.single.id,
        saved.id,
      );
      script.enqueue(
        helper,
        'POST',
        '/messages',
        reply,
        status: 201,
        body: {
          'request_id': created.id,
          'receiver_id': owner.id,
          'body': _reply,
        },
        idempotencyKey: 'qa125-message-2',
      );
      await fromHelper.sendMessage(
        requestId: created.id,
        senderId: helper.id,
        clientMessageId: 'qa125-message-2',
        body: _reply,
      );
      script.enqueue(owner, 'GET', '/requests/${created.id}/messages', [
        sent,
        reply,
      ], query: _page);
      expect(
        (await fromOwner.getMessages(
          requestId: created.id,
          currentUserId: owner.id,
        )).messages.map((row) => row.body),
        [_message, _reply],
      );

      final interval = AssistanceInterval(
        DateTime.utc(2026, 12, 21, 17),
        DateTime.utc(2026, 12, 21, 18),
        now: DateTime.utc(2026, 12, 20),
      );
      final pending = <String, dynamic>{
        'id': _windowId,
        'request_id': created.id,
        'proposer_id': owner.id,
        'confirmer_id': null,
        'replaces_window_id': null,
        ...interval.toJson(),
        'status': 'pending',
        'created_at': _createdAt,
      };
      final windowsPath = '/requests/${created.id}/assistance-windows';
      script.enqueue(
        owner,
        'POST',
        windowsPath,
        pending,
        status: 201,
        body: interval.toJson(),
        idempotencyKey: 'qa125-window-1',
      );
      final proposed = await owner.schedule.propose(
        created.id,
        interval,
        idempotencyKey: 'qa125-window-1',
      );
      expect(
        proposed.canRespond(owner.id, isParticipant: true, isActive: true),
        isFalse,
      );
      script.enqueue(helper, 'GET', windowsPath, [pending], query: _page);
      final otherView = (await helper.schedule.list(created.id)).single;
      expect(otherView.id, proposed.id);
      expect(otherView.startsAt, interval.startsAt);
      expect(
        otherView.canRespond(helper.id, isParticipant: true, isActive: true),
        isTrue,
      );
      final confirmed = {
        ...pending,
        'status': 'confirmed',
        'confirmer_id': helper.id,
      };
      script.enqueue(
        helper,
        'POST',
        '$windowsPath/${otherView.id}/confirm',
        confirmed,
      );
      expect(
        (await helper.schedule.confirm(created.id, otherView.id)).status,
        AssistanceWindowStatus.confirmed,
      );
      script.enqueue(owner, 'GET', windowsPath, [confirmed], query: _page);
      final ownerWindow = (await owner.schedule.list(created.id)).single;
      expect(ownerWindow.confirmerId, helper.id);
      expect(ownerWindow.endsAt, interval.endsAt);

      script.enqueue(
        owner,
        'PATCH',
        '/requests/${created.id}',
        _request(status: 'completed'),
        body: {'status': 'completed'},
      );
      expect(
        (await owner.requests.updateRequest(
          requestId: created.id,
          changes: {'status': 'completed'},
        )).status,
        'completed',
      );
      script.enqueue(
        helper,
        'GET',
        '/requests/${created.id}',
        _request(status: 'completed'),
      );
      expect(
        (await helper.requests.getRequestDetail(created.id)).isClosed,
        isTrue,
      );
      script.enqueue(helper, 'GET', '/requests', [], query: _feedQuery());
      expect(await _nearby(helper), isEmpty);
      script.enqueue(owner, 'GET', '/users/${owner.id}/participation', {
        'completed_assistance_count': ownerBefore + 1,
      });
      expect(await owner.profile.getParticipation(owner.id), ownerBefore + 1);
      script.enqueue(helper, 'GET', '/users/${helper.id}/participation', {
        'completed_assistance_count': helperBefore + 1,
      });
      expect(
        await helper.profile.getParticipation(helper.id),
        helperBefore + 1,
      );

      final ratingPath = '/requests/${created.id}/ratings';
      script.enqueue(
        owner,
        'POST',
        ratingPath,
        _rating(5, null),
        status: 201,
        body: {'score': 5},
      );
      final first = await owner.ratings.submit(created.id, 5);
      expect(first.submittedScore, 5);
      expect(first.receivedScore, isNull);
      script.enqueue(helper, 'GET', ratingPath, _rating(null, null));
      expect((await helper.ratings.load(created.id)).receivedScore, isNull);
      script.enqueue(
        helper,
        'POST',
        ratingPath,
        _rating(4, 5),
        status: 201,
        body: {'score': 4},
      );
      final second = await helper.ratings.submit(created.id, 4);
      expect(second.submittedScore, 4);
      expect(second.receivedScore, 5);
      script.enqueue(owner, 'GET', ratingPath, _rating(5, 4));
      expect((await owner.ratings.load(created.id)).receivedScore, 4);
      script.enqueue(
        owner,
        'POST',
        ratingPath,
        {'detail': 'Already rated.'},
        status: 409,
        body: {'score': 3},
      );
      await expectLater(
        owner.ratings.submit(created.id, 3),
        throwsA(_failure(ApiFailure.conflict)),
      );
      script.verifyComplete();
    },
  );

  test(
    'CCVO-125 canceled request is removed from feed and changes are rejected',
    () async {
      final script = _Script();
      addTearDown(script.verifyComplete);
      final owner = await _signIn(script, _requesterId, 1);
      final helper = await _signIn(script, _helperId, 2);
      final created = await _create(script, owner);
      final offer = await _submitOffer(script, owner, helper, created.id);
      await _accept(script, owner, offer);
      script.enqueue(helper, 'GET', '/users/${helper.id}/participation', {
        'completed_assistance_count': 4,
      });
      final before = await helper.profile.getParticipation(helper.id);

      final message = _messageRow(
        id: _messageId,
        sender: owner.id,
        receiver: helper.id,
        body: _message,
      );
      script.enqueue(
        owner,
        'POST',
        '/messages',
        message,
        status: 201,
        body: {
          'request_id': created.id,
          'receiver_id': helper.id,
          'body': _message,
        },
        idempotencyKey: 'qa125-before-cancel',
      );
      await owner
          .messagesTo(helper.id)
          .sendMessage(
            requestId: created.id,
            senderId: owner.id,
            clientMessageId: 'qa125-before-cancel',
            body: _message,
          );

      script.enqueue(
        owner,
        'PATCH',
        '/requests/${created.id}',
        _request(status: 'canceled'),
        body: {'status': 'canceled'},
      );
      expect(
        (await owner.requests.updateRequest(
          requestId: created.id,
          changes: {'status': 'canceled'},
        )).status,
        'canceled',
      );
      script.enqueue(
        helper,
        'GET',
        '/requests/${created.id}',
        _request(status: 'canceled'),
      );
      expect(
        (await helper.requests.getRequestDetail(created.id)).isClosed,
        isTrue,
      );
      script.enqueue(helper, 'GET', '/requests', [], query: _feedQuery());
      expect(await _nearby(helper), isEmpty);

      final messages = helper.messagesTo(owner.id);
      script.enqueue(helper, 'GET', '/requests/${created.id}/messages', [
        message,
      ], query: _page);
      expect(
        (await messages.getMessages(
          requestId: created.id,
          currentUserId: helper.id,
        )).messages.single.body,
        _message,
      );
      script.enqueue(
        helper,
        'POST',
        '/messages',
        {'detail': 'New messages are not allowed on closed requests.'},
        status: 409,
        body: {
          'request_id': created.id,
          'receiver_id': owner.id,
          'body': _reply,
        },
        idempotencyKey: 'qa125-after-cancel',
      );
      await expectLater(
        messages.sendMessage(
          requestId: created.id,
          senderId: helper.id,
          clientMessageId: 'qa125-after-cancel',
          body: _reply,
        ),
        throwsA(_failure(ApiFailure.conflict)),
      );
      final interval = AssistanceInterval(
        DateTime.utc(2026, 12, 21, 17),
        DateTime.utc(2026, 12, 21, 18),
        now: DateTime.utc(2026, 12, 20),
      );
      script.enqueue(
        helper,
        'POST',
        '/requests/${created.id}/assistance-windows',
        _closed,
        status: 409,
        body: interval.toJson(),
        idempotencyKey: 'qa125-closed-window',
      );
      await expectLater(
        helper.schedule.propose(
          created.id,
          interval,
          idempotencyKey: 'qa125-closed-window',
        ),
        throwsA(_failure(ApiFailure.conflict)),
      );
      script.enqueue(
        helper,
        'POST',
        '/requests/${created.id}/ratings',
        _closed,
        status: 409,
        body: {'score': 5},
      );
      await expectLater(
        helper.ratings.submit(created.id, 5),
        throwsA(_failure(ApiFailure.conflict)),
      );
      script.enqueue(
        owner,
        'PATCH',
        '/requests/${created.id}',
        _closed,
        status: 409,
        body: {'status': 'active'},
      );
      await expectLater(
        owner.requests.updateRequest(
          requestId: created.id,
          changes: {'status': 'active'},
        ),
        throwsA(_failure(ApiFailure.conflict)),
      );
      script.enqueue(helper, 'GET', '/users/${helper.id}/participation', {
        'completed_assistance_count': before,
      });
      expect(await helper.profile.getParticipation(helper.id), before);
      script.verifyComplete();
    },
  );

  test('CCVO-125 outsider can read public request but restricted responses fail closed', () async {
    final script = _Script();
    addTearDown(script.verifyComplete);
    final outsider = await _signIn(script, _outsiderId, 3);
    // Public request details are allowed; private coordination is not.
    script.enqueue(outsider, 'GET', '/requests/$_requestId', _request());
    expect(
      (await outsider.requests.getRequestDetail(_requestId)).id,
      _requestId,
    );
    script.enqueue(
      outsider,
      'GET',
      '/requests/$_requestId/offers',
      [],
      query: _offerPage,
    );
    expect(
      await outsider.offers.getMyOffer(
        requestId: _requestId,
        helperId: outsider.id,
      ),
      isNull,
    );
    script.enqueue(
      outsider,
      'PATCH',
      '/requests/$_requestId',
      _denied,
      status: 403,
      body: {'status': 'completed'},
    );
    await expectLater(
      outsider.requests.updateRequest(
        requestId: _requestId,
        changes: {'status': 'completed'},
      ),
      throwsA(_failure(ApiFailure.forbidden)),
    );
    script.enqueue(
      outsider,
      'POST',
      '/offers/$_offerId/accept',
      _denied,
      status: 403,
    );
    await expectLater(
      outsider.offers.acceptOffer(
        requestId: _requestId,
        offerId: _offerId,
        requesterId: outsider.id,
        requestOwnerId: _requesterId,
      ),
      throwsA(_failure(ApiFailure.forbidden)),
    );
    script.enqueue(
      outsider,
      'GET',
      '/requests/$_requestId/messages',
      _denied,
      status: 403,
      query: _page,
    );
    await expectLater(
      outsider
          .messagesTo(_requesterId)
          .getMessages(requestId: _requestId, currentUserId: outsider.id),
      throwsA(_failure(ApiFailure.forbidden)),
    );
    script.enqueue(
      outsider,
      'GET',
      '/requests/$_requestId/assistance-windows',
      _denied,
      status: 403,
      query: _page,
    );
    await expectLater(
      outsider.schedule.list(_requestId),
      throwsA(_failure(ApiFailure.forbidden)),
    );
    script.enqueue(
      outsider,
      'GET',
      '/requests/$_requestId/ratings',
      _denied,
      status: 403,
    );
    await expectLater(
      outsider.ratings.load(_requestId),
      throwsA(_failure(ApiFailure.forbidden)),
    );
    script.enqueue(outsider, 'GET', '/notifications', [], query: _inbox);
    expect(await outsider.notifications.getNotifications(), isEmpty);
    script.enqueue(outsider, 'PATCH', '/notifications/$_requesterNotice/read', {
      'detail': 'Notification not found.',
    }, status: 404);
    await expectLater(
      outsider.notifications.markAsRead(_requesterNotice),
      throwsA(_failure(ApiFailure.notFound)),
    );
    script.verifyComplete();
  });
}
