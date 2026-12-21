import 'dart:convert';

/// Guards the runtime configuration before Supabase initialization.
/// This is a misconfiguration check, not a secret scanner or JWT verifier:
/// compile-time defines may already be embedded in the app artifact.
void validateClientConfiguration({
  required String supabaseUrl,
  required String supabasePublishableKey,
  required String apiBaseUrl,
  required bool release,
}) {
  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    throw StateError(
      'Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY. '
      'Provide both using --dart-define.',
    );
  }

  _validateEndpoint(supabaseUrl, 'SUPABASE_URL', requireHttps: release);
  if (!_isPublicKey(supabasePublishableKey)) {
    throw StateError(
      'SUPABASE_PUBLISHABLE_KEY must be a public publishable or legacy anon key.',
    );
  }

  // In development, keep the existing ability to launch the auth UI alone.
  // Release builds must have both endpoints configured and use HTTPS.
  if (release || apiBaseUrl.isNotEmpty) {
    _validateEndpoint(apiBaseUrl, 'API_BASE_URL', requireHttps: release);
  }
}

void _validateEndpoint(
  String value,
  String name, {
  required bool requireHttps,
}) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.scheme != 'https' && (requireHttps || uri.scheme != 'http'))) {
    throw StateError(
      requireHttps
          ? '$name must be a valid HTTPS endpoint without credentials, query or fragment.'
          : '$name must be a valid HTTP(S) endpoint without credentials, query or fragment.',
    );
  }
}

bool _isPublicKey(String value) {
  if (value != value.trim()) return false;
  if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(value)) {
    return true;
  }
  // Decode only to reject non-anon legacy keys. Authentication and JWT
  // signature validation remain the responsibility of Supabase and FastAPI.
  final parts = value.split('.');
  if (parts.length != 3 || parts.any((part) => part.isEmpty)) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map<String, dynamic> && payload['role'] == 'anon';
  } catch (_) {
    return false;
  }
}
