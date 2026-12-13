import 'package:flutter/material.dart';

import '../../../core/localization/app_language.dart';

/// Local advisory matching, not a medical or emergency assessment.
bool containsEmergencyLanguage(String text) {
  final normalized = text
      .toLowerCase()
      .replaceAll(RegExp(r'[áàä]'), 'a')
      .replaceAll(RegExp(r'[éèë]'), 'e')
      .replaceAll(RegExp(r'[íìï]'), 'i')
      .replaceAll(RegExp(r'[óòö]'), 'o')
      .replaceAll(RegExp(r'[úùü]'), 'u')
      .replaceAll(RegExp(r'\s+'), ' ');
  return RegExp(
    r'\b(?:emergency|emergencia|911|heart attack|cardiac arrest|'
    r'cannot breathe|can.t breathe|not breathing|difficulty breathing|'
    r'chest pain|severe bleeding|unconscious|overdose|immediate danger|'
    r'suicide|suicidal|house fire|on fire|'
    r'ataque cardiaco|paro cardiaco|no puedo respirar|no puede respirar|'
    r'no respira|dificultad para respirar|dolor de pecho|'
    r'sangrado grave|inconsciente|sobredosis|peligro inmediato|'
    r'suicidio|suicida|incendio)\b',
  ).hasMatch(normalized);
}

class EmergencyGuidance extends StatefulWidget {
  const EmergencyGuidance({
    super.key,
    required this.title,
    required this.description,
  });

  final TextEditingController title;
  final TextEditingController description;

  @override
  State<EmergencyGuidance> createState() => _EmergencyGuidanceState();
}

class _EmergencyGuidanceState extends State<EmergencyGuidance> {
  bool _dismissed = false;
  late String _draft;

  String get _currentDraft =>
      '${widget.title.text}\n${widget.description.text}';

  @override
  void initState() {
    super.initState();
    _draft = _currentDraft;
    widget.title.addListener(_changed);
    widget.description.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant EmergencyGuidance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title ||
        oldWidget.description != widget.description) {
      oldWidget.title.removeListener(_changed);
      oldWidget.description.removeListener(_changed);
      widget.title.addListener(_changed);
      widget.description.addListener(_changed);
      _draft = _currentDraft;
      _dismissed = false;
    }
  }

  void _changed() {
    final next = _currentDraft;
    if (next == _draft) return;
    setState(() {
      _draft = next;
      _dismissed = false;
    });
  }

  @override
  void dispose() {
    widget.title.removeListener(_changed);
    widget.description.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed || !containsEmergencyLanguage(_draft)) {
      return const SizedBox.shrink();
    }
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        color: colors.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.emergencyGuidanceTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.onErrorContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      strings.emergencyGuidanceBody,
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.onErrorContainer,
                ),
                onPressed: () => setState(() => _dismissed = true),
                child: Text(strings.dismissEmergencyGuidance),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
