import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/config/client_configuration.dart';

const _publicKey = 'sb_publishable_test_fixture';

String _legacyKey(String role) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'role': role})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

void _validate({
  String supabaseUrl = 'https://project.example.invalid',
  String key = _publicKey,
  String apiUrl = 'https://api.example.invalid',
  bool release = true,
}) {
  validateClientConfiguration(
    supabaseUrl: supabaseUrl,
    supabasePublishableKey: key,
    apiBaseUrl: apiUrl,
    release: release,
  );
}

void main() {
  test('release accepts HTTPS endpoints and a publishable key', () {
    expect(() => _validate(), returnsNormally);
  });

  test('legacy anon key is supported', () {
    expect(() => _validate(key: _legacyKey('anon')), returnsNormally);
  });

  test('secret and service role keys are refused in every mode', () {
    for (final key in [
      'sb_secret_test_fixture',
      _legacyKey('service_role'),
      _legacyKey('authenticated'),
      'malformed',
    ]) {
      for (final release in [true, false]) {
        expect(
          () => _validate(key: key, release: release),
          throwsA(
            isA<StateError>().having(
              (error) => error.toString().contains(key),
              'does not reveal the configured key',
              isFalse,
            ),
          ),
        );
      }
    }
  });

  test('release refuses an HTTP API or Supabase endpoint', () {
    expect(() => _validate(apiUrl: 'http://10.0.2.2:8000'), throwsStateError);
    expect(
      () => _validate(supabaseUrl: 'http://project.example.invalid'),
      throwsStateError,
    );
  });

  test('development and profile can use the emulator HTTP API', () {
    expect(
      () => _validate(apiUrl: 'http://10.0.2.2:8000', release: false),
      returnsNormally,
    );
    expect(() => _validate(apiUrl: '', release: false), returnsNormally);
  });

  test('endpoints containing private credentials or fragments are refused', () {
    for (final endpoint in [
      'https://user:password@example.invalid',
      'https://api.example.invalid?token=private',
      'https://api.example.invalid#private',
      'file:///private',
      'https://',
    ]) {
      expect(
        () => _validate(apiUrl: endpoint, release: false),
        throwsA(
          isA<StateError>().having(
            (error) => error.toString().contains(endpoint),
            'does not echo the endpoint',
            isFalse,
          ),
        ),
      );
    }
  });

  test('release requires client and backend configuration', () {
    expect(() => _validate(apiUrl: ''), throwsStateError);
    expect(() => _validate(supabaseUrl: ''), throwsStateError);
    expect(() => _validate(key: ''), throwsStateError);
  });
}
