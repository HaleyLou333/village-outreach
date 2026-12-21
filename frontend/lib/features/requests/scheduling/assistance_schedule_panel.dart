import 'dart:math';

import 'package:flutter/material.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/localization/app_language.dart';
import '../services/request_service.dart';
import 'assistance_schedule_repository.dart';
import 'assistance_schedule_time.dart';
import 'assistance_window.dart';

String _t(BuildContext context, String en, String es) =>
    AppStrings.of(context).spanish ? es : en;
String _stamp(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class AssistanceSchedulePanel extends StatefulWidget {
  const AssistanceSchedulePanel({
    super.key,
    required this.repository,
    required this.requestId,
    required this.userId,
    required this.active,
  });
  final AssistanceScheduleRepository repository;
  final String requestId, userId;
  final bool active;
  @override
  State<AssistanceSchedulePanel> createState() =>
      _AssistanceSchedulePanelState();
}

class _AssistanceSchedulePanelState extends State<AssistanceSchedulePanel> {
  List<AssistanceWindow> _rows = [];
  bool _loading = true, _denied = false, _busy = false;
  String? _error;
  String? _proposalKey;
  AssistanceInterval? _retryInterval;
  String? _retryReplacesWindowId;
  @override
  void initState() {
    super.initState();
    tzdata.initializeTimeZones();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _denied = false;
    });
    try {
      final rows = <AssistanceWindow>[];
      for (var offset = 0; offset <= 10000; offset += 100) {
        final page = await widget.repository.list(
          widget.requestId,
          limit: 100,
          offset: offset,
        );
        rows.addAll(page);
        if (page.length < 100) {
          break;
        }
        if (offset == 10000) {
          throw StateError('History limit');
        }
      }
      if (mounted) {
        setState(() => _rows = rows.reversed.toList());
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _denied = e is RequestApiException && e.statusCode == 403;
          _error = _denied
              ? null
              : AppStrings.of(context).apiErrorMessage(
                  e,
                  fallback: _t(
                    context,
                    'Unable to load schedule.',
                    'No se pudo cargar el horario.',
                  ),
                );
          if (e is RequestApiException &&
              [401, 403, 404].contains(e.statusCode)) {
            _rows = [];
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _action(
    Future<AssistanceWindow> Function() action, {
    bool proposal = false,
  }) async {
    if (_busy || _loading) return;
    setState(() => _busy = true);
    try {
      await action();
      if (proposal) {
        _retryInterval = null;
        _proposalKey = null;
        _retryReplacesWindowId = null;
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.of(context).apiErrorMessage(
                error,
                fallback: _t(
                  context,
                  'Unable to update schedule. Refresh and try again.',
                  'No se pudo actualizar el horario. Actualiza e inténtalo de nuevo.',
                ),
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        await _load();
      }
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _propose({String? replacesWindowId}) async {
    final interval = await showDialog<AssistanceInterval>(
      context: context,
      builder: (_) => _ProposalDialog(replacing: replacesWindowId != null),
    );
    if (!mounted || interval == null) {
      return;
    }
    if (_retryInterval?.startsAt != interval.startsAt ||
        _retryInterval?.endsAt != interval.endsAt ||
        _retryReplacesWindowId != replacesWindowId) {
      _proposalKey = null;
    }
    _retryInterval = interval;
    _retryReplacesWindowId = replacesWindowId;
    final random = Random.secure();
    _proposalKey ??= List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _action(
      () => widget.repository.propose(
        widget.requestId,
        interval,
        idempotencyKey: _proposalKey!,
        replacesWindowId: replacesWindowId,
      ),
      proposal: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final confirmed = _rows
        .where((row) => row.status == AssistanceWindowStatus.confirmed)
        .firstOrNull;
    final pending = _rows.any(
      (r) => r.status == AssistanceWindowStatus.pending,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(context, 'Assistance schedule', 'Horario de asistencia'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_loading) const LinearProgressIndicator(),
            if (_denied)
              Text(
                _t(
                  context,
                  'Scheduling is available after a helper is accepted, for participants only.',
                  'El horario está disponible para los participantes después de aceptar a un ayudante.',
                ),
              ),
            if (_error != null) Text(_error!),
            if (!_loading)
              OutlinedButton(
                onPressed: _busy ? null : _load,
                child: Text(
                  _t(context, 'Refresh schedule', 'Actualizar horario'),
                ),
              ),
            if (!_loading && !_denied && _error == null) ...[
              if (_rows.isEmpty)
                Text(
                  _t(
                    context,
                    'No assistance windows yet.',
                    'Aún no hay horarios de asistencia.',
                  ),
                ),
              for (final row in _rows) ...[
                const Divider(),
                Text(switch (row.status) {
                  AssistanceWindowStatus.pending =>
                    row.replacesWindowId == null
                        ? _t(context, 'Pending', 'Pendiente')
                        : _t(
                            context,
                            'Replacement pending',
                            'Cambio pendiente',
                          ),
                  AssistanceWindowStatus.confirmed => _t(
                    context,
                    'Confirmed',
                    'Confirmado',
                  ),
                  AssistanceWindowStatus.declined => _t(
                    context,
                    'Declined',
                    'Rechazado',
                  ),
                  AssistanceWindowStatus.superseded => _t(
                    context,
                    'Revised',
                    'Revisado',
                  ),
                }),
                Text(
                  '${_stamp(row.startsAt.toLocal())} – ${_stamp(row.endsAt.toLocal())} (${_t(context, 'device time', 'hora del dispositivo')})',
                ),
                Text(
                  '${_stamp(row.startsAt.toUtc())} – ${_stamp(row.endsAt.toUtc())} UTC',
                ),
                if (row.canRespond(
                  widget.userId,
                  isParticipant: true,
                  isActive: widget.active,
                )) ...[
                  FilledButton(
                    onPressed: _busy || !row.startsAt.isAfter(DateTime.now())
                        ? null
                        : () => _action(
                            () => widget.repository.confirm(
                              widget.requestId,
                              row.id,
                            ),
                          ),
                    child: Text(_t(context, 'Confirm', 'Confirmar')),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _action(
                            () => widget.repository.decline(
                              widget.requestId,
                              row.id,
                            ),
                          ),
                    child: Text(_t(context, 'Decline', 'Rechazar')),
                  ),
                ],
              ],
              if (widget.active)
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _propose(replacesWindowId: confirmed?.id),
                  child: Text(
                    confirmed != null
                        ? _t(context, 'Reschedule', 'Reprogramar')
                        : pending
                        ? _t(
                            context,
                            'Propose different time',
                            'Proponer otro horario',
                          )
                        : _t(
                            context,
                            'Propose assistance window',
                            'Proponer horario de asistencia',
                          ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProposalDialog extends StatefulWidget {
  const _ProposalDialog({required this.replacing});
  final bool replacing;
  @override
  State<_ProposalDialog> createState() => _ProposalDialogState();
}

class _ProposalDialogState extends State<_ProposalDialog> {
  String _zone = 'America/Phoenix';
  DateTime? _start, _end;
  int? _startChoice, _endChoice;
  final _zones = [
    'America/Phoenix',
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Los_Angeles',
    'America/Anchorage',
    'Pacific/Honolulu',
    'UTC',
  ];
  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (!mounted || date == null) {
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (!mounted || time == null) {
      return;
    }
    final wall = DateTime.utc(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        _start = wall;
        _startChoice = null;
      } else {
        _end = wall;
        _endChoice = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final zone = tz.getLocation(_zone);
    final starts = _start == null
        ? <DateTime>[]
        : resolveWallTime(_start!, zone);
    final ends = _end == null ? <DateTime>[] : resolveWallTime(_end!, zone);
    DateTime? chosen(List<DateTime> values, int? choice) => values.length == 1
        ? values.first
        : choice == null || choice >= values.length
        ? null
        : values[choice];
    final start = chosen(starts, _startChoice), end = chosen(ends, _endChoice);
    AssistanceInterval? interval;
    if (start != null && end != null) {
      try {
        interval = AssistanceInterval(start, end, now: DateTime.now());
      } on ArgumentError {
        /* Invalid interval stays disabled. */
      }
    }
    Widget occurrence(List<DateTime> values, bool isStart) =>
        DropdownButton<int>(
          value: isStart ? _startChoice : _endChoice,
          isExpanded: true,
          hint: Text(_t(context, 'Choose occurrence', 'Elige la ocurrencia')),
          items: [
            for (var i = 0; i < values.length; i++)
              DropdownMenuItem(
                value: i,
                child: Text('${_stamp(values[i])} UTC'),
              ),
          ],
          onChanged: (v) => setState(() {
            if (isStart) {
              _startChoice = v;
            } else {
              _endChoice = v;
            }
          }),
        );
    return AlertDialog(
      title: Text(
        widget.replacing
            ? _t(
                context,
                'Propose replacement time',
                'Proponer un nuevo horario',
              )
            : _t(
                context,
                'Propose assistance window',
                'Proponer horario de asistencia',
              ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(
                context,
                'Timezone (select explicitly)',
                'Zona horaria (selecciona explícitamente)',
              ),
            ),
            DropdownButton<String>(
              isExpanded: true,
              value: _zone,
              items: _zones
                  .map((z) => DropdownMenuItem(value: z, child: Text(z)))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _zone = v;
                    _startChoice = null;
                    _endChoice = null;
                  });
                }
              },
            ),
            OutlinedButton(
              onPressed: () => _pick(true),
              child: Text(
                '${_t(context, 'Start', 'Inicio')}: ${_start == null ? '—' : _stamp(_start!)}',
              ),
            ),
            if (starts.length > 1) occurrence(starts, true),
            OutlinedButton(
              onPressed: () => _pick(false),
              child: Text(
                '${_t(context, 'End', 'Fin')}: ${_end == null ? '—' : _stamp(_end!)}',
              ),
            ),
            if (ends.length > 1) occurrence(ends, false),
            if ((_start != null && starts.isEmpty) ||
                (_end != null && ends.isEmpty))
              Text(
                _t(
                  context,
                  'This local time does not exist due to a clock change.',
                  'Esta hora local no existe debido a un cambio de reloj.',
                ),
              ),
            if (start != null && end != null && interval == null)
              Text(
                _t(
                  context,
                  'Start must be in the future and end must follow start.',
                  'El inicio debe ser futuro y el fin posterior al inicio.',
                ),
              ),
            if (interval != null) ...[
              Text(
                _t(
                  context,
                  'Review converted interval',
                  'Revisar intervalo convertido',
                ),
              ),
              Text(
                '${_stamp(interval.startsAt)} – ${_stamp(interval.endsAt)} UTC',
              ),
              Text(
                '${_stamp(interval.startsAt.toLocal())} – ${_stamp(interval.endsAt.toLocal())} (${_t(context, 'device time', 'hora del dispositivo')})',
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t(context, 'Cancel', 'Cancelar')),
        ),
        FilledButton(
          onPressed: interval == null
              ? null
              : () => Navigator.pop(context, interval),
          child: Text(_t(context, 'Submit proposal', 'Enviar propuesta')),
        ),
      ],
    );
  }
}
