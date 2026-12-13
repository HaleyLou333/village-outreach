import '../services/request_service.dart';
import 'assistance_window.dart';
import 'assistance_schedule_time.dart';

abstract class AssistanceScheduleRepository {
  Future<List<AssistanceWindow>> list(
    String requestId, {
    int limit = 20,
    int offset = 0,
  });
  Future<AssistanceWindow> propose(
    String requestId,
    AssistanceInterval interval, {
    required String idempotencyKey,
    String? replacesWindowId,
  });
  Future<AssistanceWindow> confirm(String requestId, String windowId);
  Future<AssistanceWindow> decline(String requestId, String windowId);
}

/// Uses the existing authenticated transport. Its owner manages disposal.
class ApiAssistanceScheduleRepository implements AssistanceScheduleRepository {
  final RequestService service;
  const ApiAssistanceScheduleRepository(this.service);
  String _path(String id) =>
      '/requests/${Uri.encodeComponent(id)}/assistance-windows';
  AssistanceWindow _decode(dynamic data) =>
      AssistanceWindow.fromJson(data as Map<String, dynamic>);

  @override
  Future<List<AssistanceWindow>> list(
    String requestId, {
    int limit = 20,
    int offset = 0,
  }) async {
    if (limit < 1 || limit > 100 || offset < 0 || offset > 10000) {
      throw ArgumentError('Invalid pagination');
    }
    final data = await service.requestJson(
      'GET',
      _path(requestId),
      operation: 'Load assistance windows',
      query: {'limit': '$limit', 'offset': '$offset'},
    );
    return (data as List<dynamic>).map(_decode).toList();
  }

  @override
  Future<AssistanceWindow> propose(
    String requestId,
    AssistanceInterval interval, {
    required String idempotencyKey,
    String? replacesWindowId,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9._:-]{8,128}$').hasMatch(idempotencyKey)) {
      throw ArgumentError('Invalid idempotency key');
    }
    final path = _path(requestId);
    final replacementPath = replacesWindowId == null
        ? path
        : '$path/${Uri.encodeComponent(replacesWindowId)}/reschedule';
    return _decode(
      await service.requestJson(
        'POST',
        replacementPath,
        operation: 'Propose assistance window',
        body: interval.toJson(),
        idempotencyKey: idempotencyKey,
      ),
    );
  }

  Future<AssistanceWindow> _respond(
    String requestId,
    String windowId,
    String action,
  ) async => _decode(
    await service.requestJson(
      'POST',
      '${_path(requestId)}/${Uri.encodeComponent(windowId)}/$action',
      operation: '$action assistance window',
    ),
  );

  @override
  Future<AssistanceWindow> confirm(String requestId, String windowId) =>
      _respond(requestId, windowId, 'confirm');
  @override
  Future<AssistanceWindow> decline(String requestId, String windowId) =>
      _respond(requestId, windowId, 'decline');
}
