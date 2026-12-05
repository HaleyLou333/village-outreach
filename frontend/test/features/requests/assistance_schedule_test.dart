import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:village_outreach/features/requests/scheduling/assistance_schedule_time.dart';
import 'package:village_outreach/features/requests/scheduling/assistance_window.dart';

void main() {
  setUpAll(tzdata.initializeTimeZones);
  test('Eastern winter time maps to UTC and Phoenix', () {
    final result = resolveWallTime(
      DateTime.utc(2026, 12, 2, 12),
      tz.getLocation('America/New_York'),
    );
    expect(result, [DateTime.utc(2026, 12, 2, 17)]);
    expect(
      tz.TZDateTime.from(result.single, tz.getLocation('America/Phoenix')).hour,
      10,
    );
  });
  test('DST gap is rejected', () {
    expect(
      resolveWallTime(
        DateTime.utc(2027, 3, 14, 2, 30),
        tz.getLocation('America/New_York'),
      ),
      isEmpty,
    );
  });
  test('DST overlap requires explicit occurrence', () {
    expect(
      resolveWallTime(
        DateTime.utc(2027, 11, 7, 1, 30),
        tz.getLocation('America/New_York'),
      ),
      [DateTime.utc(2027, 11, 7, 5, 30), DateTime.utc(2027, 11, 7, 6, 30)],
    );
  });
  test('past and reversed intervals rejected', () {
    final now = DateTime.utc(2026, 12, 1);
    expect(
      () =>
          AssistanceInterval(now, now.add(const Duration(hours: 1)), now: now),
      throwsArgumentError,
    );
    expect(
      () => AssistanceInterval(
        now.add(const Duration(hours: 2)),
        now.add(const Duration(hours: 1)),
        now: now,
      ),
      throwsArgumentError,
    );
  });
  test('interval serializes UTC', () {
    final interval = AssistanceInterval(
      DateTime.parse('2026-12-02T12:00:00-05:00'),
      DateTime.parse('2026-12-02T14:00:00-05:00'),
      now: DateTime.utc(2026, 12, 1),
    );
    expect(interval.toJson(), {
      'starts_at': '2026-12-02T17:00:00.000Z',
      'ends_at': '2026-12-02T19:00:00.000Z',
    });
  });
  test('only other active participant can respond', () {
    final window = AssistanceWindow.fromJson({
      'id': 'w',
      'request_id': 'r',
      'proposer_id': 'a',
      'confirmer_id': null,
      'starts_at': '2026-12-02T17:00:00Z',
      'ends_at': '2026-12-02T19:00:00Z',
      'created_at': '2026-12-01T00:00:00Z',
      'status': 'pending',
    });
    expect(
      window.canRespond('a', isParticipant: true, isActive: true),
      isFalse,
    );
    expect(window.canRespond('b', isParticipant: true, isActive: true), isTrue);
    expect(
      window.canRespond('c', isParticipant: false, isActive: true),
      isFalse,
    );
    expect(
      window.canRespond('b', isParticipant: true, isActive: false),
      isFalse,
    );
  });
}
