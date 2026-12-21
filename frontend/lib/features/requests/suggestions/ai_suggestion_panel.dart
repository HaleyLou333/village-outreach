import 'package:flutter/material.dart';

import '../../../core/localization/app_language.dart';
import 'ai_suggestions.dart';

class AiSuggestionPanel extends StatefulWidget {
  final AiSuggestionRepository repository;
  final TextEditingController description;
  final ValueChanged<String> onCategory;
  final ValueChanged<String> onUrgency;
  final bool enabled;
  const AiSuggestionPanel({
    super.key,
    required this.repository,
    required this.description,
    required this.onCategory,
    required this.onUrgency,
    this.enabled = true,
  });

  @override
  State<AiSuggestionPanel> createState() => _AiSuggestionPanelState();
}

class _AiSuggestionPanelState extends State<AiSuggestionPanel> {
  AiSuggestions? _result;
  bool _loading = false;
  bool _unavailable = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.description.addListener(_changed);
  }

  void _changed() {
    setState(() {
      _generation++;
      _loading = false;
      _result = null;
      _unavailable = false;
    });
  }

  @override
  void dispose() {
    widget.description.removeListener(_changed);
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _result = null;
      _unavailable = false;
    });
    try {
      final result = await widget.repository
          .suggest(widget.description.text)
          .timeout(const Duration(seconds: 12));
      if (!mounted || generation != _generation) return;
      setState(() {
        _result = result;
        _unavailable = !result.available;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _unavailable = true);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    String tr(String en, String es) => s.spanish ? es : en;
    final category = _result?.category;
    final urgency = _result?.urgency;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Optional AI suggestions', 'Sugerencias opcionales de IA'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              tr(
                'Request suggestions to send your description to the suggestion service. Avoid including names, contact details or exact addresses. You can ignore or edit suggestions.',
                'Solicita sugerencias para enviar tu descripción al servicio. Evita incluir nombres, datos de contacto o direcciones exactas. Puedes ignorar o editar las sugerencias.',
              ),
            ),
            OutlinedButton(
              onPressed:
                  widget.enabled &&
                      !_loading &&
                      widget.description.text.trim().isNotEmpty
                  ? _load
                  : null,
              child: Text(tr('Get suggestions', 'Obtener sugerencias')),
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_unavailable)
              Text(
                tr(
                  'Suggestions unavailable. Continue manually or try again.',
                  'Sugerencias no disponibles. Continúa manualmente o inténtalo de nuevo.',
                ),
              ),
            if (category != null) ...[
              Text('${s.categoryField}: ${s.requestCategory(category)}'),
              OutlinedButton(
                onPressed: widget.enabled
                    ? () => widget.onCategory(category)
                    : null,
                child: Text(
                  tr('Use suggested category', 'Usar categoría sugerida'),
                ),
              ),
            ],
            if (urgency != null) ...[
              Text(
                '${s.urgencyField}: ${urgency == 'standard' ? s.standardUrgency : s.timeSensitiveUrgency}',
              ),
              OutlinedButton(
                onPressed: widget.enabled
                    ? () => widget.onUrgency(urgency)
                    : null,
                child: Text(
                  tr('Use suggested urgency', 'Usar urgencia sugerida'),
                ),
              ),
            ],
            if (_result?.available == true)
              TextButton(
                onPressed: widget.enabled ? _changed : null,
                child: Text(tr('Dismiss suggestions', 'Descartar sugerencias')),
              ),
          ],
        ),
      ),
    );
  }
}
