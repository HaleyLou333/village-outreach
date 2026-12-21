import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/core/network/single_flight.dart';

void main() {
  test(
    'shares in-flight future but does not cache completed results',
    () async {
      final flight = SingleFlight<int>();
      final pending = Completer<int>();
      var calls = 0;
      Future<int> load() {
        calls++;
        return pending.future;
      }

      final first = flight.run(load);
      final second = flight.run(load);
      expect(identical(first, second), isTrue);
      expect(calls, 1);
      pending.complete(42);
      expect(await first, 42);
      expect(await second, 42);
      expect(await flight.run(() async => 7), 7);
    },
  );

  test('shares failures and allows a fresh retry', () async {
    final flight = SingleFlight<int>();
    final pending = Completer<int>();
    final first = flight.run(() => pending.future);
    final second = flight.run(() async => 99);
    expect(identical(first, second), isTrue);
    final failure = StateError('fixture unavailable');
    final checked = expectLater(first, throwsA(same(failure)));
    pending.completeError(failure);
    await checked;
    expect(await flight.run(() async => 8), 8);
  });

  test('clears pending state after synchronous operation failure', () async {
    final flight = SingleFlight<int>();
    await expectLater(
      flight.run(() => throw StateError('fixture failure')),
      throwsStateError,
    );
    expect(await flight.run(() async => 9), 9);
  });
}
