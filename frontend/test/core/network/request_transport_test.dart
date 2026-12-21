import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:village_outreach/features/requests/services/request_service.dart';

void main() {
  late SupabaseClient supabase;
  late int authCalls;
  late bool authRefreshRejected;
  late String authUserId;

  setUp(() async {
    authCalls = 0;
    authRefreshRejected = false;
    authUserId = '00000000-0000-0000-0000-000000000001';
    final expiry =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000;
    String segment(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    supabase = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        authCalls++;
        if (authRefreshRejected) {
          return http.Response(
            '{"error":"invalid_grant","error_description":"Refresh token rejected"}',
            400,
            headers: {'content-type': 'application/json'},
          );
        }
        final token =
            '${segment({'alg': 'HS256'})}.${segment({'exp': expiry, 'sub': authUserId})}.test';
        return http.Response(
          jsonEncode({
            'access_token': token,
            'token_type': 'bearer',
            'refresh_token': 'test-refresh',
            'expires_in': 3600,
            'user': {
              'id': authUserId,
              'aud': 'authenticated',
              'email': 'test@example.invalid',
              'app_metadata': {},
              'user_metadata': {},
              'created_at': '2026-11-01T12:00:00Z',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
    await supabase.auth.signInWithPassword(
      email: 'test@example.invalid',
      password: 'test-only',
    );
  });

  tearDown(() async => supabase.dispose());

  RequestService transport(MockClient client, {Duration? timeout}) {
    addTearDown(client.close);
    final service = RequestService(
      supabase: supabase,
      httpClient: client,
      baseUrl: 'https://api.example.invalid',
      requestTimeout: timeout ?? const Duration(seconds: 1),
    );
    addTearDown(service.dispose);
    return service;
  }

  Future<dynamic> load(RequestService service) =>
      service.requestJson('GET', '/requests', operation: 'load requests');

  TypeMatcher<RequestApiException> failure(ApiFailure kind) =>
      isA<RequestApiException>().having((e) => e.failure, 'failure', kind);

  test(
    'client connection failure is sanitized and manual retry succeeds',
    () async {
      var calls = 0;
      final service = transport(
        MockClient((request) async {
          calls++;
          if (calls == 1) throw http.ClientException('private URL/token');
          return http.Response('[]', 200);
        }),
      );
      await expectLater(
        load(service),
        throwsA(
          failure(ApiFailure.connection).having(
            (e) => e.toString(),
            'safe text',
            isNot(contains('private')),
          ),
        ),
      );
      expect(calls, 1);
      expect(await load(service), isEmpty);
      expect(calls, 2);
    },
  );

  test(
    'timeout releases caller and retry reuses caller idempotency key',
    () async {
      final pending = Completer<http.Response>();
      final requests = <http.Request>[];
      final service = transport(
        MockClient((request) {
          requests.add(request);
          if (requests.length == 1) return pending.future;
          return Future.value(http.Response('{"saved":true}', 200));
        }),
        timeout: const Duration(milliseconds: 20),
      );
      Future<dynamic> submit() => service.requestJson(
        'POST',
        '/requests',
        operation: 'create request',
        body: {'title': 'Test draft'},
        idempotencyKey: 'same-key-123',
      );
      await expectLater(submit(), throwsA(failure(ApiFailure.timeout)));
      expect(requests, hasLength(1));
      expect(await submit(), {'saved': true});
      expect(requests, hasLength(2));
      expect(requests.first.body, requests.last.body);
      String? key(http.Request request) => request.headers.entries
          .firstWhere((entry) => entry.key.toLowerCase() == 'idempotency-key')
          .value;
      expect(key(requests.first), 'same-key-123');
      expect(key(requests.last), key(requests.first));
      pending.complete(http.Response('{"saved":true}', 200));
    },
  );

  for (final status in [400, 403, 404, 409, 422, 429, 503, 504]) {
    test(
      'HTTP $status preserves status but hides arbitrary response detail',
      () async {
        final service = transport(
          MockClient(
            (_) async => http.Response(
              '{"detail":"secret database stack trace","code":"test_code","fields":[]}',
              status,
            ),
          ),
        );
        await expectLater(
          load(service),
          throwsA(
            isA<RequestApiException>()
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.code, 'code', 'test_code')
                .having(
                  (e) => e.message,
                  'safe text',
                  isNot(contains('secret')),
                ),
          ),
        );
      },
    );
  }

  test('malformed success response is classified as unexpected', () async {
    final service = transport(
      MockClient((_) async => http.Response('not JSON', 200)),
    );
    await expectLater(load(service), throwsA(failure(ApiFailure.unexpected)));
  });

  test('401 refresh retries once, then reports service unavailable', () async {
    var calls = 0;
    final service = transport(
      MockClient((_) async {
        calls++;
        return http.Response('{}', calls == 1 ? 401 : 503);
      }),
    );
    await expectLater(load(service), throwsA(failure(ApiFailure.unavailable)));
    expect(calls, 2);
    expect(authCalls, 2);
  });

  test(
    'rejected credential and failed refresh cannot retain protected results',
    () async {
      authRefreshRejected = true;
      var calls = 0;
      final service = transport(
        MockClient((_) async {
          calls++;
          return http.Response('{}', 401);
        }),
      );
      await expectLater(
        load(service),
        throwsA(
          failure(ApiFailure.unauthenticated).having(
            (error) => error.failure.canRetainLoadedData,
            'retention allowed',
            false,
          ),
        ),
      );
      expect(calls, 1);
    },
  );

  // CCVO-124: A delayed response must never cross an account boundary,
  // including a 401 that would normally trigger refresh/retry.
  for (final status in [200, 401, 503]) {
    test(
      'Late HTTP $status response is discarded after account switch',
      () async {
        final started = Completer<void>();
        final pending = Completer<http.Response>();
        var calls = 0;
        final service = transport(
          MockClient((_) {
            calls++;
            if (calls == 1) {
              started.complete();
              return pending.future;
            }
            return Future.value(http.Response('[]', 200));
          }),
          timeout: const Duration(seconds: 10),
        );
        final result = load(service);
        final assertion = expectLater(
          result,
          throwsA(failure(ApiFailure.unauthenticated)),
        );
        await started.future;
        authUserId = '00000000-0000-0000-0000-000000000002';
        await supabase.auth.signInWithPassword(
          email: 'second@example.invalid',
          password: 'test-only',
        );
        expect(supabase.auth.currentSession?.user.id, authUserId);
        pending.complete(http.Response('[]', status));
        await assertion;
        expect(calls, 1);
        expect(authCalls, 2);
      },
    );
  }

  test(
    'closed message conflict retains the existing fixed domain signal',
    () async {
      final service = transport(
        MockClient(
          (_) async => http.Response(
            '{"detail":"New messages are not allowed on closed requests."}',
            409,
          ),
        ),
      );
      await expectLater(
        load(service),
        throwsA(
          isA<RequestApiException>().having(
            (e) => e.message,
            'closed message signal',
            'New messages are not allowed on closed requests.',
          ),
        ),
      );
    },
  );
}
