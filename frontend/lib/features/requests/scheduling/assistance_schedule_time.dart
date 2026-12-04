import 'package:timezone/timezone.dart' as tz;

/// Resolves a wall-clock minute to every matching UTC instant. An empty list
/// means a DST gap; two results mean the user must choose an occurrence.
/// Supports modern IANA zones with minute-aligned UTC offsets.
List<DateTime> resolveWallTime(DateTime wall, tz.Location zone) {
  final nominal = DateTime.utc(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
  );
  final matches = <DateTime>[];
  for (var offset = -14 * 60; offset <= 14 * 60; offset++) {
    final candidate = nominal.subtract(Duration(minutes: offset));
    final local = tz.TZDateTime.from(candidate, zone);
    if (local.year == wall.year &&
        local.month == wall.month &&
        local.day == wall.day &&
        local.hour == wall.hour &&
        local.minute == wall.minute &&
        local.second == 0) {
      matches.add(candidate);
    }
  }
  return matches..sort();
}

class AssistanceInterval {
  final DateTime startsAt, endsAt;
  AssistanceInterval(DateTime start, DateTime end, {required DateTime now})
    : startsAt = start.toUtc(),
      endsAt = end.toUtc() {
    if (!startsAt.isAfter(now)) {
      throw ArgumentError('Start must be in the future.');
    }
    if (!endsAt.isAfter(startsAt)) {
      throw ArgumentError('End must follow start.');
    }
  }
  Map<String, dynamic> toJson() => {
    'starts_at': startsAt.toIso8601String(),
    'ends_at': endsAt.toIso8601String(),
  };
}
