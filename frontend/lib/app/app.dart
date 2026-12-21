import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/theme/app_theme.dart';
import '../core/preferences/distance_preference.dart';
import '../core/localization/app_language.dart';
import '../features/auth/screens/sign_in_screen.dart';
import '../features/auth/screens/reset_password_screen.dart';
import '../features/auth/auth_service.dart';
import '../features/auth/auth_route_observer.dart';
import '../core/network/api_failure.dart';
import '../features/home/home_screen.dart';
import '../features/onboarding/onboarding_gate.dart';

class VillageOutreachApp extends StatefulWidget {
  const VillageOutreachApp({super.key});

  @override
  State<VillageOutreachApp> createState() => _VillageOutreachAppState();
}

class _VillageOutreachAppState extends State<VillageOutreachApp> {
  final AppLanguageController _language = AppLanguageController();
  final DistancePreference _distance = DistancePreference();
  final AuthRouteObserver _authRoutes = AuthRouteObserver();
  @override
  void initState() {
    super.initState();
    _language.load();
    _distance.load();
  }

  @override
  void dispose() {
    _language.dispose();
    _distance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DistancePreferenceScope(
      controller: _distance,
      child: AppLanguageScope(
        controller: _language,
        child: ListenableBuilder(
          listenable: _language,
          builder: (context, _) => MaterialApp(
            locale: _language.locale,
            supportedLocales: const [Locale('en'), Locale('es')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            title: 'Village Outreach',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            navigatorObservers: [_authRoutes],
            home: AuthGate(routeObserver: _authRoutes),
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    this.authService,
    this.homeBuilder,
    this.routeObserver,
  });
  final AuthService? authService;
  final WidgetBuilder? homeBuilder;
  final AuthRouteObserver? routeObserver;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  late final _auth = widget.authService ?? AuthService();
  StreamSubscription<AuthState>? _subscription;
  Timer? _expiryTimer;
  Session? _session;
  bool _locked = false;
  bool _recovering = false;
  int _boundaryGeneration = 0;
  bool _routeClearPending = false;
  bool _linkError = false;
  bool _sessionExpired = false;

  // Supabase owns token renewal. This gate independently controls whether
  // authenticated content may remain visible while renewal is unavailable.
  bool _isUsable(Session? session) =>
      session != null &&
      session.accessToken.isNotEmpty &&
      session.expiresAt != null &&
      !session.isExpired;

  bool get _hasAccess => _session != null && !_locked;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = _auth.currentSession;
    _locked = _session != null && !_isUsable(_session);
    _sessionExpired = _locked;
    _subscription = _auth.authChanges.listen(
      _handleAuthState,
      onError: _handleAuthError,
    );
    _scheduleExpiry();
  }

  void _handleAuthState(AuthState state) {
    if (!mounted) return;
    final previous = _session;
    final next = state.event == AuthChangeEvent.signedOut
        ? null
        : state.session;
    // Ignore a queued event for an account the SDK no longer holds. The
    // current account's event will establish its own navigation boundary.
    if (next != null && _auth.currentSession?.user.id != next.user.id) {
      if (_hasAccess && _auth.currentSession?.user.id != previous?.user.id) {
        _lockSession();
      }
      return;
    }
    final accountChanged = previous?.user.id != next?.user.id;
    final wasLocked = _locked;
    final recoveryEvent =
        state.event == AuthChangeEvent.passwordRecovery && next != null;
    // A repeated event containing the invalidated token cannot unlock access.
    // A newly issued, valid credential or a different account may do so.
    final nextLocked =
        next != null &&
        (!_isUsable(next) ||
            (wasLocked &&
                !accountChanged &&
                previous?.accessToken == next.accessToken));
    final boundaryChanged =
        accountChanged ||
        wasLocked != nextLocked ||
        recoveryEvent ||
        state.event == AuthChangeEvent.signedOut;

    setState(() {
      _session = next;
      _locked = nextLocked;
      _sessionExpired = nextLocked || (next == null && _sessionExpired);
      if (accountChanged || next == null) _recovering = false;
      if (recoveryEvent) _recovering = true;
      if (boundaryChanged) {
        _boundaryGeneration++;
        _linkError = false;
      }
    });
    _scheduleExpiry();
    if (boundaryChanged) _showRootRoute();
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final session = _session;
    final expiresAt = session?.expiresAt;
    if (!_hasAccess || session == null || expiresAt == null) return;
    final delay = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000)
        .difference(DateTime.now());
    _expiryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (mounted && identical(_session, session)) _lockSession();
    });
  }

  void _lockSession() {
    if (!mounted || _session == null || _locked) return;
    _expiryTimer?.cancel();
    _expiryTimer = null;
    setState(() {
      _locked = true;
      _sessionExpired = true;
      _linkError = false;
      _boundaryGeneration++;
      // Keep recovery mode tied to this account until a valid recovery
      // completes or the account changes; a refresh must not bypass it.
    });
    _showRootRoute();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_hasAccess) return;
    final current = _auth.currentSession;
    // Timers may be delayed while Android is backgrounded. Check before
    // allowing the previous screen to continue displaying private content.
    if (!_isUsable(_session) ||
        current?.user.id != _session?.user.id ||
        !_isUsable(current)) {
      _lockSession();
    }
  }

  void _handleAuthError(Object error, StackTrace stack) {
    if (!mounted) return;
    const linkErrors = {
      'otp_expired',
      'flow_state_expired',
      'flow_state_not_found',
      'bad_code_verifier',
      'access_denied',
    };
    final isLinkError =
        error is AuthPKCEGrantCodeExchangeError ||
        (error is AuthException &&
            (linkErrors.contains(error.code) ||
                linkErrors.contains(error.statusCode)));
    if (isLinkError) {
      setState(() => _linkError = true);
      _showRootRoute();
      return;
    }
    const revokedSessionCodes = {
      'refresh_token_not_found',
      'refresh_token_already_used',
      'session_not_found',
      'session_expired',
      'user_not_found',
      'user_banned',
      'invalid_grant',
    };
    final isRevoked =
        error is AuthException &&
        (revokedSessionCodes.contains(error.code) ||
            revokedSessionCodes.contains(error.statusCode) ||
            error.statusCode == '401');
    if (_session != null &&
        (isRevoked || !_isUsable(_session) || _auth.currentSession == null)) {
      _lockSession();
      return;
    }
    if (_locked) return;
    // Transient failures with a still-valid session preserve unsaved forms.
    final generation = _boundaryGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _boundaryGeneration && !_locked) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).authRefreshFailed)),
        );
      }
    });
    // A stream error need not otherwise schedule a frame.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _showRootRoute() {
    if (_routeClearPending) return;
    _routeClearPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _routeClearPending = false;
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.clearSnackBars();
      messenger?.removeCurrentSnackBar();
      final observer = widget.routeObserver;
      if (observer != null && observer.navigator != null) {
        observer.clearAboveRoot();
      } else {
        // Supports embedding the gate in a test or another root navigator.
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiryTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _finishRecovery(int generation) {
    if (!_hasAccess || !_recovering || generation != _boundaryGeneration) {
      return;
    }
    setState(() {
      _recovering = false;
      _boundaryGeneration++;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.of(context).passwordUpdated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final generation = _boundaryGeneration;
    final Widget page;
    if (!_hasAccess) {
      page = SignInScreen(key: ValueKey(generation), authService: _auth);
    } else if (_recovering) {
      page = ResetPasswordScreen(
        key: ValueKey(generation),
        authService: _auth,
        onCompleted: () => _finishRecovery(generation),
      );
    } else {
      page = OnboardingGate(
        key: ValueKey((_session!.user.id, generation)),
        userId: _session!.user.id,
        homeBuilder: widget.homeBuilder ?? (_) => const HomeScreen(),
      );
    }
    // Keep the root page in the same slot when a banner appears or is
    // dismissed so a harmless link error does not remount authenticated UI.
    return Column(
      children: [
        if (_linkError)
          SafeArea(
            bottom: false,
            child: MaterialBanner(
              content: Text(AppStrings.of(context).authLinkFailed),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _linkError = false),
                  child: Text(AppStrings.of(context).dismiss),
                ),
              ],
            ),
          ),
        if (_sessionExpired && !_hasAccess)
          SafeArea(
            bottom: false,
            child: MaterialBanner(
              content: Text(
                AppStrings.of(context)
                    .apiFailureMessage(ApiFailure.unauthenticated),
              ),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _sessionExpired = false),
                  child: Text(AppStrings.of(context).dismiss),
                ),
              ],
            ),
          ),
        Expanded(key: const ValueKey('auth-root-page'), child: page),
      ],
    );
  }
}
