import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Pretends the tab goes to the background ([hidden]) or comes back:
/// `document.visibilityState` overridden, then a `visibilitychange` event.
void setTabHidden(bool hidden) {
  var document = globalContext['document'];
  if (!document.isA<JSObject>()) {
    return;
  }
  var target = document as JSObject;
  if (hidden) {
    (globalContext['Object'] as JSObject).callMethod<JSAny?>(
      'defineProperty'.toJS,
      target,
      'visibilityState'.toJS,
      {'value': 'hidden', 'configurable': true}.jsify(),
    );
  } else {
    // The getter of the prototype again.
    target.delete('visibilityState'.toJS);
  }
  target.callMethod<JSAny?>(
    'dispatchEvent'.toJS,
    (globalContext['Event'] as JSFunction).callAsConstructor<JSObject>(
      'visibilitychange'.toJS,
    ),
  );
}
