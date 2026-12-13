import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/services/reconnect_sync.dart';

void main() {
  test(
    'a real reconnect bypasses backoff once, routine signals do not',
    () async {
      final calls = <bool>[];
      final queue = ReconnectSync((force) async => calls.add(force));
      await queue.connectivityChanged(true);
      await queue.connectivityChanged(false);
      await queue.connectivityChanged(true);
      await queue.connectivityChanged(true);
      expect(calls, [false, true, false]);
    },
  );

  test(
    'reconnection during an in-flight failure queues one forced pass',
    () async {
      final gate = Completer<void>();
      final calls = <bool>[];
      final queue = ReconnectSync((force) async {
        calls.add(force);
        await gate.future;
      });
      final first = queue.request();
      await queue.connectivityChanged(false);
      await queue.connectivityChanged(true);
      await queue.request(force: true);
      expect(calls, [false]);
      gate.complete();
      await first;
      expect(calls, [false, true]);
    },
  );

  test('disposing cancels the pending retry', () async {
    final gate = Completer<void>();
    var count = 0;
    final queue = ReconnectSync((_) async {
      count++;
      await gate.future;
    });
    final first = queue.request();
    await queue.request(force: true);
    queue.dispose();
    gate.complete();
    await first;
    expect(count, 1);
  });
}
