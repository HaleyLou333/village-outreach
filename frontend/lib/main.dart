import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/client_configuration.dart';
import 'features/auth/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  validateClientConfiguration(
    supabaseUrl: supabaseUrl,
    supabasePublishableKey: supabasePublishableKey,
    apiBaseUrl: const String.fromEnvironment('API_BASE_URL'),
    release: kReleaseMode,
  );

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      detectSessionInUriPredicate: isAppAuthCallback,
    ),
  );

  runApp(const VillageOutreachApp());
}
