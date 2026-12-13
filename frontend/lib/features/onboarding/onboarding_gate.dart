import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'onboarding_screen.dart';

/// Mount with a user-specific key so account changes discard prior UI state.
class OnboardingGate extends StatefulWidget {
  const OnboardingGate({
    super.key,
    required this.userId,
    required this.homeBuilder,
  });

  final String userId;
  final WidgetBuilder homeBuilder;

  static String preferenceKey(String userId) =>
      'onboarding.completed.v1.$userId';

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  bool? _completed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var completed = true;
    try {
      final preferences = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 2),
      );
      completed =
          preferences.getBool(OnboardingGate.preferenceKey(widget.userId)) ??
          false;
    } catch (_) {
      // Optional guidance must never prevent access to the application.
    }
    if (mounted) setState(() => _completed = completed);
  }

  void _finish() {
    if (_completed == true) return;
    final key = OnboardingGate.preferenceKey(widget.userId);
    setState(() => _completed = true);
    unawaited(_persist(key));
  }

  Future<void> _persist(String key) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(key, true);
    } catch (_) {
      // Continue to home even when persistence is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_completed == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_completed!) return OnboardingScreen(onFinished: _finish);
    return widget.homeBuilder(context);
  }
}
