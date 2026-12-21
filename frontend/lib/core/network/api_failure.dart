import 'dart:async';

import 'package:http/http.dart' as http;

/// Stable, UI-independent categories. Never use server text to choose UI copy.
enum ApiFailure {
  connection,
  timeout,
  unavailable,
  rateLimited,
  unauthenticated,
  forbidden,
  notFound,
  conflict,
  invalidInput,
  unexpected;

  /// Only temporary transport/service failures may retain previously loaded
  /// data. Authorization, validation, and unknown failures fail closed.
  bool get canRetainLoadedData => switch (this) {
    connection || timeout || unavailable || rateLimited => true,
    _ => false,
  };

  static ApiFailure fromStatus(int? status) {
    if (status == 504 || status == 408) return timeout;
    if (status != null && status >= 500 && status <= 599) return unavailable;
    return switch (status) {
      400 || 422 => invalidInput,
      401 => unauthenticated,
      403 => forbidden,
      404 => notFound,
      409 => conflict,
      429 => rateLimited,
      _ => unexpected,
    };
  }

  static ApiFailure fromError(Object error) => switch (error) {
    RequestApiException(:final failure) => failure,
    TimeoutException() => timeout,
    http.ClientException() => connection,
    _ => unexpected,
  };
}

/// Structured API exception for form and owner-action handling.
/// [message] is service-owned text; render localized copy from [failure].
class RequestApiException implements Exception {
  final int? statusCode;
  final String message;
  final String? code;
  final List<dynamic> fields;
  final ApiFailure? kind;

  const RequestApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.fields = const [],
    this.kind,
  });

  ApiFailure get failure => kind ?? ApiFailure.fromStatus(statusCode);

  @override
  String toString() => message;
}
