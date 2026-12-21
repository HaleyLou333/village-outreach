import 'package:flutter/material.dart';

import '../../../core/localization/app_language.dart';
import '../services/request_service.dart';
import 'request_rating.dart';
import 'request_rating_repository.dart';

class RequestRatingPanel extends StatefulWidget {
  final String requestId;
  final RequestRatingRepository repository;
  final bool completed;
  const RequestRatingPanel({
    super.key,
    required this.requestId,
    required this.repository,
    required this.completed,
  });

  @override
  State<RequestRatingPanel> createState() => _RequestRatingPanelState();
}

class _RequestRatingPanelState extends State<RequestRatingPanel> {
  RequestRating? _rating;
  int _selected = 0;
  bool _busy = true;
  bool _restricted = false;
  String? _loadError;
  String? _submitError;

  String tr(String en, String es) => AppStrings.of(context).spanish ? es : en;

  @override
  void initState() {
    super.initState();
    if (widget.completed) _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _loadError = null;
      _submitError = null;
    });
    try {
      final result = await widget.repository.load(widget.requestId);
      if (!mounted) return;
      setState(() {
        _rating = result;
        _restricted = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _restricted =
            error is RequestApiException &&
            [403, 404, 409].contains(error.statusCode);
        _loadError = _restricted
            ? null
            : AppStrings.of(context).apiErrorMessage(
                error,
                fallback: tr(
                  'Ratings are unavailable. Please try again.',
                  'Las calificaciones no están disponibles. Inténtalo de nuevo.',
                ),
              );
        _rating = null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || _selected == 0 || _rating?.submittedScore != null) return;
    setState(() {
      _busy = true;
      _submitError = null;
    });
    try {
      final result = await widget.repository.submit(
        widget.requestId,
        _selected,
      );
      if (!mounted) return;
      setState(() => _rating = result);
    } catch (error) {
      if (!mounted) return;
      if (error is RequestApiException &&
          [403, 404, 409].contains(error.statusCode)) {
        await _load();
      } else {
        setState(
          () => _submitError = AppStrings.of(context).apiErrorMessage(
            error,
            fallback: tr(
              'Rating could not be saved. Retry with your selected score.',
              'No se pudo guardar la calificación. Reintenta con la puntuación seleccionada.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.completed || _restricted) return const SizedBox.shrink();
    final saved = _rating?.submittedScore;
    final received = _rating?.receivedScore;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'Rate your assistance experience',
                'Califica tu experiencia de ayuda',
              ),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (_busy) const LinearProgressIndicator(),
            if (_loadError != null) ...[
              Text(_loadError!),
              TextButton(
                onPressed: _busy ? null : _load,
                child: Text(tr('Retry', 'Reintentar')),
              ),
            ] else if (_rating != null) ...[
              if (saved == null) ...[
                Text(
                  tr(
                    'Select one to five stars. You can submit only once.',
                    'Selecciona de una a cinco estrellas. Solo puedes enviar una calificación.',
                  ),
                ),
                Wrap(
                  children: List.generate(5, (index) {
                    final score = index + 1;
                    return IconButton(
                      key: ValueKey('rating-star-$score'),
                      tooltip: tr('$score of 5 stars', '$score de 5 estrellas'),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _selected = score),
                      icon: Icon(
                        score <= _selected ? Icons.star : Icons.star_border,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    );
                  }),
                ),
                Text(tr('Selected: $_selected/5', 'Selección: $_selected/5')),
                Text(
                  tr(
                    'Your received rating is visible only after both participants submit.',
                    'La calificación recibida solo se muestra cuando ambos participantes envían la suya.',
                  ),
                ),
                if (_submitError != null) Text(_submitError!),
                FilledButton(
                  onPressed: _busy || _selected == 0 ? null : _submit,
                  child: Text(
                    _submitError != null
                        ? tr('Retry submission', 'Reintentar envío')
                        : tr('Submit rating', 'Enviar calificación'),
                  ),
                ),
              ] else ...[
                Text(tr('Your rating was saved', 'Tu calificación se guardó')),
                Text(
                  tr(
                    'Your submitted rating: $saved/5',
                    'Tu calificación enviada: $saved/5',
                  ),
                ),
                if (received == null) ...[
                  Text(
                    tr(
                      'Waiting for the other participant',
                      'Esperando al otro participante',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : _load,
                    child: Text(
                      tr(
                        'Refresh rating status',
                        'Actualizar estado de calificación',
                      ),
                    ),
                  ),
                ] else
                  Text(
                    tr(
                      'Rating received: $received/5',
                      'Calificación recibida: $received/5',
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
