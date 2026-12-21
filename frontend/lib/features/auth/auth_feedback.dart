import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization/app_language.dart';
import '../../core/network/api_failure.dart';

/// Persistent, screen-reader announced feedback for an authentication step.
class AuthFeedback extends StatelessWidget {
  const AuthFeedback({
    super.key,
    required this.title,
    required this.message,
    this.error = false,
    this.icon = Icons.check_circle_outline,
  });
  final String title;
  final String message;
  final bool error;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = error
        ? colors.onErrorContainer
        : colors.onSecondaryContainer;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: error ? colors.errorContainer : colors.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(error ? Icons.error_outline : icon, color: foreground),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: foreground),
                  ),
                  const SizedBox(height: 6),
                  Text(message, style: TextStyle(color: foreground)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AuthBusyLabel extends StatelessWidget {
  const AuthBusyLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(width: 12),
      Text(label),
    ],
  );
}

/// Classify errors by stable codes only. Never retain or display raw provider
/// diagnostics, email addresses, tokens, or other potentially private values.
enum AuthIssue {
  invalidCredentials,
  emailUnconfirmed,
  rateLimited,
  weakPassword,
  samePassword,
  expired,
  timeout,
  connection,
  unavailable,
  unexpected;

  static AuthIssue fromError(Object error) {
    if (error is TimeoutException) return timeout;
    if (error is AuthRetryableFetchException || error is http.ClientException) {
      return connection;
    }
    if (error is AuthException) {
      if (error.statusCode == '429') return rateLimited;
      final code = switch (error.code) {
        'invalid_credentials' => invalidCredentials,
        'email_not_confirmed' => emailUnconfirmed,
        'over_email_send_rate_limit' ||
        'over_request_rate_limit' ||
        'over_sms_send_rate_limit' => rateLimited,
        'weak_password' => weakPassword,
        'same_password' => samePassword,
        'session_not_found' ||
        'session_expired' ||
        'otp_expired' ||
        'reauthentication_needed' => expired,
        _ => unexpected,
      };
      if (code != unexpected) return code;
      final status = int.tryParse(error.statusCode ?? '');
      if (status == 408 || status == 504) return timeout;
      if (status != null && status >= 500 && status < 600) return unavailable;
    }
    return unexpected;
  }
}

enum AuthAction { signIn, signUp, requestEmail, updatePassword }

String authIssueMessage(
  AuthIssue issue,
  AuthAction action,
  AppStrings strings,
) {
  // Preserve private-account-neutral recovery/confirmation feedback.
  if (action == AuthAction.requestEmail) {
    return issue == AuthIssue.rateLimited
        ? strings.authEmailRateLimited
        : strings.authEmailRequestFailed;
  }
  if (issue == AuthIssue.rateLimited) return strings.authRateLimited;
  if (issue == AuthIssue.timeout) {
    return strings.apiFailureMessage(ApiFailure.timeout);
  }
  if (issue == AuthIssue.connection) {
    return strings.apiFailureMessage(ApiFailure.connection);
  }
  if (issue == AuthIssue.unavailable) {
    return strings.apiFailureMessage(ApiFailure.unavailable);
  }
  if (action == AuthAction.signIn) {
    return switch (issue) {
      AuthIssue.invalidCredentials => strings.authInvalidCredentials,
      AuthIssue.emailUnconfirmed => strings.authEmailUnconfirmed,
      _ => strings.signInFailed,
    };
  }
  if (action == AuthAction.signUp) {
    return issue == AuthIssue.weakPassword
        ? strings.authWeakPassword
        : strings.accountFailed;
  }
  return switch (issue) {
    AuthIssue.samePassword => strings.authSamePassword,
    AuthIssue.weakPassword => strings.authWeakPassword,
    AuthIssue.expired => strings.authResetExpired,
    _ => strings.authPasswordUpdateFailed,
  };
}
