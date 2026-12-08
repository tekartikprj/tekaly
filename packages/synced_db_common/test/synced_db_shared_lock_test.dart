import 'dart:async';

import 'package:tekaly_synced_db_common/synced_db_common.dart';
import 'package:test/test.dart';

import 'synced_db_shared_lock_test_web_utils.dart'
    if (dart.library.io) 'synced_db_shared_lock_test_io_utils.dart';

void main() {
  test('result and error', () async {
    expect(await syncedDbSharedLock('test_result', () async => 1), 1);
    await expectLater(
      syncedDbSharedLock<int>('test_error', () async => throw StateError('x')),
      throwsStateError,
    );
    // Released after an error.
    expect(await syncedDbSharedLock('test_error', () async => 2), 2);
  });

  test('one holder at a time in a browser', () async {
    var events = <String>[];
    var firstStarted = Completer<void>();
    var releaseFirst = Completer<void>();
    var first = syncedDbSharedLock('test_order', () async {
      events.add('first start');
      firstStarted.complete();
      await releaseFirst.future;
      events.add('first end');
    });
    await firstStarted.future;
    var second = syncedDbSharedLock('test_order', () async {
      events.add('second');
    });
    // Another name is not blocked.
    await syncedDbSharedLock('test_other', () async {
      events.add('other');
    });
    releaseFirst.complete();
    await Future.wait([first, second]);
    expect(events, ['first start', 'other', 'first end', 'second']);
  }, testOn: 'browser');

  test('a holder that never releases blocks the others for a while', () async {
    expect(syncedDbSharedLockTimeout, const Duration(seconds: 20));
    var events = <String>[];
    var firstStarted = Completer<void>();
    var releaseFirst = Completer<void>();
    var first = syncedDbSharedLock('test_stuck', () async {
      events.add('first start');
      firstStarted.complete();
      await releaseFirst.future;
      events.add('first end');
    });
    await firstStarted.future;
    var sw = Stopwatch()..start();
    // Run without the lock once the wait is over.
    expect(
      await syncedDbSharedLock('test_stuck', () async {
        events.add('second');
        return 2;
      }, timeout: const Duration(milliseconds: 300)),
      2,
    );
    expect(sw.elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 250)));
    // Its errors too.
    await expectLater(
      syncedDbSharedLock<int>(
        'test_stuck',
        () async => throw StateError('x'),
        timeout: const Duration(milliseconds: 100),
      ),
      throwsStateError,
    );
    releaseFirst.complete();
    await first;
    expect(events, ['first start', 'second', 'first end']);
    // Released: granted at once again, the wait not aborted meanwhile.
    expect(
      await syncedDbSharedLock('test_stuck', () async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return 3;
      }, timeout: const Duration(milliseconds: 50)),
      3,
    );
  }, testOn: 'browser');

  test('a tab going to the background releases it', () async {
    var events = <String>[];
    var firstStarted = Completer<void>();
    var releaseFirst = Completer<void>();
    var first = syncedDbSharedLock('test_hidden', () async {
      events.add('first start');
      firstStarted.complete();
      await releaseFirst.future;
      events.add('first end');
    });
    await firstStarted.future;
    var second = syncedDbSharedLock('test_hidden', () async {
      events.add('second');
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(events, ['first start']);
    setTabHidden(true);
    try {
      // Granted at once, not after the 20 s of the timeout.
      await second.timeout(const Duration(seconds: 5));
    } finally {
      setTabHidden(false);
    }
    releaseFirst.complete();
    await first;
    expect(events, ['first start', 'second', 'first end']);
  }, testOn: 'browser');
}
