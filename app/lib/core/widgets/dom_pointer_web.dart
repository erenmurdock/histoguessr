import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Calls [onDown] on every DOM `pointerdown` in the page, in the capture
/// phase: also for presses that Flutter never sees (a platform view such as
/// the MapLibre map takes its pointer events directly from the browser).
/// Returns the function that removes the listener.
void Function() listenDomPointerDown(void Function() onDown) {
  final listener = ((web.Event _) => onDown()).toJS;
  final options = web.AddEventListenerOptions(capture: true);
  web.document.addEventListener('pointerdown', listener, options);
  return () => web.document.removeEventListener(
    'pointerdown',
    listener,
    web.EventListenerOptions(capture: true),
  );
}
