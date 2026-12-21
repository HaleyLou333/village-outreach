import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/api_failure.dart';
import '../models/help_request.dart';

export '../../../core/network/api_failure.dart';

/// Repository interface for dependency injection and testing.
abstract class RequestRepository {
  Future<List<HelpRequest>> getNearbyRequests({
    required double latitude,
    required double longitude,
    double radiusKm = 10,
    String? category,
    String? urgency,
    int limit = 20,
    int offset = 0,
  });

  Future<HelpRequest> getRequestDetail(String requestId);

  Future<HelpRequest> createRequest({
    required Map<String, dynamic> data,
    required String idempotencyKey,
  });

  Future<HelpRequest> updateRequest({
    required String requestId,
    required Map<String, dynamic> changes,
  });
}

/// Handles communication with the Village Outreach FastAPI backend.
class RequestService implements RequestRepository {
  final String _baseUrl;

  final SupabaseClient _supabase;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final Duration requestTimeout;

  RequestService({
    SupabaseClient? supabase,
    http.Client? httpClient,
    String? baseUrl,
    this.requestTimeout = const Duration(seconds: 15),
  }) : _supabase = supabase ?? Supabase.instance.client,
       _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _baseUrl = baseUrl ?? const String.fromEnvironment('API_BASE_URL');

  /// Reuses the signed-in transport for related request operations.
  Future<dynamic> requestJson(
    String method,
    String path, {
    required String operation,
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    final response = await _authorizedRequest(
      method,
      _buildUri(path, queryParameters: query),
      body: body,
      additionalHeaders: {'Idempotency-Key': ?idempotencyKey},
    );

    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const RequestApiException(
        'The service returned an unexpected response.',
      );
    }
  }

  /// Retrieves active requests matching all selected filters.
  ///
  /// Category and urgency are optional. When omitted, the API
  /// returns all categories and urgency levels.
  ///
  /// The default search radius is 10 km.
  ///
  /// Filtering is performed by the backend before pagination.
  @override
  Future<List<HelpRequest>> getNearbyRequests({
    required double latitude,
    required double longitude,
    double radiusKm = 10,
    String? category,
    String? urgency,
    int limit = 20,
    int offset = 0,
  }) async {
    const validCategories = {
      'FOOD_ASSISTANCE',
      'TRANSPORTATION',
      'CHILDCARE',
      'DONATED_ITEMS',
      'DELIVERY_HELP',
      'LOCAL_SERVICES',
    };

    const validUrgencies = {'standard', 'time_sensitive'};

    // Validate coordinates.
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw const RequestApiException('Invalid latitude.');
    }

    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      throw const RequestApiException('Invalid longitude.');
    }

    // Match the backend radius constraints.
    if (!radiusKm.isFinite || radiusKm <= 0 || radiusKm > 100) {
      throw const RequestApiException(
        'Distance must be greater than 0 and no more than 100 km.',
      );
    }

    // Validate category and urgency before sending the request.
    if (category != null && !validCategories.contains(category)) {
      throw const RequestApiException('Invalid request category.');
    }

    if (urgency != null && !validUrgencies.contains(urgency)) {
      throw const RequestApiException('Invalid request urgency.');
    }

    // Match the backend pagination constraints.
    if (limit < 1 || limit > 100) {
      throw const RequestApiException('Page size must be between 1 and 100.');
    }

    if (offset < 0 || offset > 10000) {
      throw const RequestApiException('Invalid pagination offset.');
    }

    final uri = _buildUri(
      '/requests',
      queryParameters: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
        'radius_km': radiusKm.toString(),
        'limit': limit.toString(),
        'offset': offset.toString(),
        'category': ?category,
        'urgency': ?urgency,
      },
    );

    final response = await _authorizedRequest('GET', uri);

    try {
      final decoded = jsonDecode(response.body);

      if (decoded is! List) {
        throw const FormatException('Expected a list of requests.');
      }

      final requests = decoded
          .map((item) => HelpRequest.fromJson(item as Map<String, dynamic>))
          .toList();

      return requests;
    } catch (_) {
      throw const RequestApiException(
        'The server returned an unexpected requests response.',
      );
    }
  }

  /// Retrieves the full details of a single request.
  @override
  Future<HelpRequest> getRequestDetail(String requestId) async {
    final uri = _buildUri('/requests/${Uri.encodeComponent(requestId)}');

    final response = await _authorizedRequest('GET', uri);

    return _decodeRequest(response);
  }

  /// Creates a request using a caller-provided idempotency key.
  ///
  /// IMPORTANT:
  /// The caller must reuse the same key AND unchanged payload when
  /// retrying an uncertain submission. A new request needs a new key.
  @override
  Future<HelpRequest> createRequest({
    required Map<String, dynamic> data,
    required String idempotencyKey,
  }) async {
    final uri = _buildUri('/requests');

    if (!RegExp(r'^[A-Za-z0-9._:-]{8,128}$').hasMatch(idempotencyKey)) {
      throw const RequestApiException('Invalid request submission key.');
    }

    final response = await _authorizedRequest(
      'POST',
      uri,
      body: data,
      additionalHeaders: {'Idempotency-Key': idempotencyKey},
    );

    return _decodeRequest(response);
  }

  /// Updates an existing request.
  ///
  /// The backend enforces ownership and rejects changes to
  /// completed or canceled requests.
  @override
  Future<HelpRequest> updateRequest({
    required String requestId,
    required Map<String, dynamic> changes,
  }) async {
    if (changes.isEmpty) {
      throw const RequestApiException('At least one field must be updated.');
    }

    final uri = _buildUri('/requests/${Uri.encodeComponent(requestId)}');

    final response = await _authorizedRequest('PATCH', uri, body: changes);

    return _decodeRequest(response);
  }

  /// Builds API URLs and validates configuration.
  Uri _buildUri(String path, {Map<String, String>? queryParameters}) {
    if (_baseUrl.trim().isEmpty) {
      throw const RequestApiException('The service is not configured.');
    }

    final baseUri = Uri.tryParse(_baseUrl);

    if (baseUri == null ||
        (baseUri.scheme != 'http' && baseUri.scheme != 'https') ||
        baseUri.host.isEmpty) {
      throw const RequestApiException('The service is not configured.');
    }

    final normalizedBase = _baseUrl.replaceFirst(RegExp(r'/$'), '');

    return Uri.parse('$normalizedBase$path')
        .replace(queryParameters: queryParameters);
  }

  /// Performs authenticated GET, POST, and PATCH operations.
  ///
  /// A 401 response triggers one Supabase token refresh.
  /// The original request is retried with the refreshed token.
  Future<http.Response> _authorizedRequest(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
    Map<String, String>? additionalHeaders,
  }) async {
    final session = _supabase.auth.currentSession;

    if (session == null || session.accessToken.isEmpty) {
      throw const RequestApiException(
        'You must be signed in to continue.',
        statusCode: 401,
      );
    }

    final token = session.accessToken;
    final accountId = session.user.id;

    void verifyAccount() {
      if (_supabase.auth.currentSession?.user.id != accountId) {
        throw const RequestApiException(
          'Your session has expired. Please sign in again.',
          statusCode: 401,
        );
      }
    }

    Future<http.Response> send(String accessToken) async {
      final headers = <String, String>{
        'Authorization': 'Bearer $accessToken',
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
        ...?additionalHeaders,
      };

      final encodedBody = body == null ? null : jsonEncode(body);

      switch (method) {
        case 'GET':
          return _httpClient.get(uri, headers: headers).timeout(requestTimeout);

        case 'POST':
          return _httpClient
              .post(uri, headers: headers, body: encodedBody)
              .timeout(requestTimeout);

        case 'PATCH':
          return _httpClient
              .patch(uri, headers: headers, body: encodedBody)
              .timeout(requestTimeout);

        default:
          throw const RequestApiException('Unsupported HTTP operation.');
      }
    }

    Future<http.Response> sendForAccount(String accessToken) async {
      verifyAccount();
      try {
        return await _sendSafely(() => send(accessToken));
      } finally {
        verifyAccount();
      }
    }

    var response = await sendForAccount(token);

    if (response.statusCode == 401) {
      late final String refreshedToken;
      try {
        verifyAccount();

        final refreshed = await _supabase.auth.refreshSession().timeout(
          requestTimeout,
        );

        final newToken = refreshed.session?.accessToken;
        if (newToken == null ||
            newToken.isEmpty ||
            refreshed.session?.user.id != accountId ||
            _supabase.auth.currentSession?.user.id != accountId) {
          throw const RequestApiException('No refreshed access token.');
        }
        refreshedToken = newToken;
      } catch (_) {
        // The API rejected this credential. Until refresh succeeds, do not
        // retain protected results as though this were only a network failure.
        throw const RequestApiException(
          'Your session has expired. Please sign in again.',
          statusCode: 401,
        );
      }

      response = await sendForAccount(refreshedToken);
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }

    throw _parseApiError(response);
  }

  /// Do not automatically retry transport failures: a mutation might already
  /// have reached the server. The caller controls retries and idempotency.
  Future<http.Response> _sendSafely(
    Future<http.Response> Function() send,
  ) async {
    try {
      return await send();
    } on RequestApiException {
      rethrow;
    } on TimeoutException {
      throw const RequestApiException(
        'The service took too long to respond. Please try again.',
        kind: ApiFailure.timeout,
      );
    } on http.ClientException {
      throw const RequestApiException(
        'Unable to connect to the service. Check your connection and try again.',
        kind: ApiFailure.connection,
      );
    } catch (_) {
      throw const RequestApiException(
        'Unable to complete the operation. Please try again.',
      );
    }
  }

  /// Keep structured metadata for existing callers, but never expose arbitrary
  /// backend detail as the exception's display text.
  RequestApiException _parseApiError(http.Response response) {
    String? detail;
    String? code;
    List<dynamic> fields = const [];

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['detail'] is String) {
          detail = decoded['detail'] as String;
        }
        if (decoded['code'] is String) {
          code = decoded['code'] as String;
        }
        if (decoded['fields'] is List) {
          fields = decoded['fields'] as List<dynamic>;
        }
      }
    } catch (_) {
      // Non-JSON responses still use the status-based message.
    }

    final failure = ApiFailure.fromStatus(response.statusCode);
    // Preserve the existing closed-conversation signal without forwarding
    // arbitrary backend text. The messaging UI uses this fixed message.
    final message = switch (failure) {
      ApiFailure.conflict
          when detail == 'New messages are not allowed on closed requests.' =>
        'New messages are not allowed on closed requests.',
      ApiFailure.invalidInput => 'Please review the information entered.',
      ApiFailure.unauthenticated =>
        'Your session expired. Please sign in again.',
      ApiFailure.forbidden => 'You do not have permission for this operation.',
      ApiFailure.notFound => 'The requested item could not be found.',
      ApiFailure.conflict =>
        'This operation conflicts with an existing change.',
      ApiFailure.timeout =>
        'The service took too long to respond. Please retry.',
      ApiFailure.rateLimited => 'Too many requests. Please wait and try again.',
      ApiFailure.unavailable =>
        'The service is temporarily unavailable. Please retry.',
      _ => 'Unable to complete the operation. Please try again.',
    };

    return RequestApiException(
      message,
      statusCode: response.statusCode,
      code: code,
      fields: fields,
    );
  }

  /// Parses a successful single-request response.
  HelpRequest _decodeRequest(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected a request object.');
      }

      return HelpRequest.fromJson(decoded);
    } catch (_) {
      throw const RequestApiException(
        'The server returned an unexpected request response.',
      );
    }
  }

  /// Releases the HTTP client owned by this service.
  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}
