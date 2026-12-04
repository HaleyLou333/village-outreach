enum AssistanceWindowStatus { pending, confirmed, declined, superseded }

class AssistanceWindow {
  final String id, requestId, proposerId;
  final String? confirmerId;
  final String? replacesWindowId;
  final DateTime startsAt, endsAt, createdAt;
  final AssistanceWindowStatus status;

  const AssistanceWindow({
    required this.id,
    required this.requestId,
    required this.proposerId,
    required this.confirmerId,
    this.replacesWindowId,
    required this.startsAt,
    required this.endsAt,
    required this.createdAt,
    required this.status,
  });

  factory AssistanceWindow.fromJson(Map<String, dynamic> json) {
    DateTime timestamp(String key) {
      final value = DateTime.parse(json[key] as String);
      if (!value.isUtc) throw FormatException('Missing timezone: $key');
      return value;
    }

    return AssistanceWindow(
      id: json['id'] as String,
      requestId: json['request_id'] as String,
      proposerId: json['proposer_id'] as String,
      confirmerId: json['confirmer_id'] as String?,
      replacesWindowId: json['replaces_window_id'] as String?,
      startsAt: timestamp('starts_at'),
      endsAt: timestamp('ends_at'),
      createdAt: timestamp('created_at'),
      status: AssistanceWindowStatus.values.byName(json['status'] as String),
    );
  }

  bool canRespond(
    String userId, {
    required bool isParticipant,
    required bool isActive,
  }) =>
      isParticipant &&
      isActive &&
      userId != proposerId &&
      status == AssistanceWindowStatus.pending;
}
