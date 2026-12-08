import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:synchronized/global_lock.dart';

import 'synced_db_shared_lock_common.dart';

/// Run [action] holding the lock [name] shared by the browser tabs of the
/// same origin ([GlobalLock], the Web Locks API): the other tabs requesting
/// it wait until [action] is done.
///
/// A tab never blocks the others for good:
/// - the lock is waited for [timeout] at most ([syncedDbSharedLockTimeout] by
///   default), then [action] runs without it (a tab holding it in a sync
///   that never ends: a write waiting for the network);
/// - a tab going to the background releases it, its [action] goes on
///   without it (iOS freezes a background tab, which would keep it until
///   it comes back).
Future<T> syncedDbSharedLock<T>(
  String name,
  Future<T> Function() action, {
  Duration? timeout,
}) async {
  timeout ??= syncedDbSharedLockTimeout;
  GlobalLockHandle handle;
  try {
    handle = await GlobalLock(name).acquire(timeout: timeout);
  } catch (e) {
    // ignore: avoid_print
    print('shared lock $name not granted after $timeout, run without it: $e');
    return await action();
  }
  var stopWatching = _releaseWhenHidden(handle);
  try {
    return await action();
  } finally {
    stopWatching();
    await handle.release();
  }
}

/// Releases [handle] once the tab goes to the background, until the function
/// returned is called. Nothing without a document (a worker).
void Function() _releaseWhenHidden(GlobalLockHandle handle) {
  var document = globalContext['document'];
  if (!document.isA<JSObject>()) {
    return () {};
  }
  var target = document as JSObject;
  void onVisibilityChange(JSAny? event) {
    if (target['visibilityState'].dartify() == 'hidden') {
      unawaited(handle.release());
    }
  }

  var listener = onVisibilityChange.toJS;
  target.callMethod<JSAny?>(
    'addEventListener'.toJS,
    'visibilitychange'.toJS,
    listener,
  );
  return () => target.callMethod<JSAny?>(
    'removeEventListener'.toJS,
    'visibilitychange'.toJS,
    listener,
  );
}
