import 'package:flutter/material.dart';

import '../../core/localization/app_language.dart';

int parseParticipation(Object? data) {
  if (data is Map<String, dynamic>) {
    final count = data['completed_assistance_count'];
    if (count is int && count >= 0) return count;
  }
  throw const FormatException('Invalid participation response');
}

class ParticipationIndicator extends StatefulWidget {
  const ParticipationIndicator({super.key, required this.load});
  final Future<int> Function() load;

  @override
  State<ParticipationIndicator> createState() => _ParticipationIndicatorState();
}

class _ParticipationIndicatorState extends State<ParticipationIndicator> {
  late Future<int> _result;

  @override
  void initState() {
    super.initState();
    _result = Future.sync(widget.load);
  }

  @override
  Widget build(BuildContext context) {
    final es = AppStrings.of(context).spanish;
    return FutureBuilder<int>(
      future: _result,
      builder: (context, snapshot) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            es ? 'Participación comunitaria' : 'Community participation',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (snapshot.connectionState != ConnectionState.done)
            Text(es ? 'Cargando participación…' : 'Loading participation…')
          else if (snapshot.hasError || !snapshot.hasData) ...[
            Text(
              es ? 'Participación no disponible' : 'Participation unavailable',
            ),
            TextButton(
              onPressed: () => setState(() {
                _result = Future.sync(widget.load);
              }),
              child: Text(es ? 'Reintentar' : 'Retry'),
            ),
          ] else if (snapshot.data == 0)
            Text(
              es
                  ? 'Sin participación completada registrada'
                  : 'No completed participation recorded',
            )
          else
            Text(
              es
                  ? 'Solicitudes completadas: ${snapshot.data}'
                  : 'Completed requests: ${snapshot.data}',
            ),
          Text(
            es
                ? 'Cuenta solicitudes completadas con un ayudante aceptado, una vez por solicitud, como solicitante o ayudante aceptado.'
                : 'Counts completed requests with an accepted helper, once per request, as requester or accepted helper.',
          ),
          Text(
            es
                ? 'No verifica la identidad ni garantiza la seguridad.'
                : 'This is not identity verification or a safety guarantee.',
          ),
        ],
      ),
    );
  }
}
