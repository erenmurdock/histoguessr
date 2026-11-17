import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Browser-like `:focus-visible` rule, in one place.
///
/// Flutter's own `FocusHighlightMode` is not enough: on desktop/web a mouse
/// click switches it to `traditional` (only real touch switches to `touch`),
/// so a click would still draw the focus ring. This tracks the last input
/// instead: any pointer press (mouse, touch, stylus) hides focus rings, any
/// key press shows them. Widgets draw their ring only while they have focus
/// AND [keyboardActive] is true; clicking still moves focus, just without a ring.
abstract final class InputModality {
  static final ValueNotifier<bool> _keyboardActive = ValueNotifier<bool>(true);
  static int _users = 0;

  /// True after the last key press, false after the last pointer press.
  /// Starts true: a first Tab shows the ring.
  static ValueListenable<bool> get keyboardActive => _keyboardActive;

  /// Widgets that draw a focus ring call this in `initState` and [detach] in
  /// `dispose`. The global input listeners exist only while at least one
  /// such widget is alive (so nothing leaks between app/test lifetimes).
  static void attach() {
    if (_users++ == 0) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  static void detach() {
    if (--_users == 0) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
      HardwareKeyboard.instance.removeHandler(_onKey);
    }
  }

  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _keyboardActive.value = false;
  }

  static bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _keyboardActive.value = true;
    return false; // never consumes the event
  }

  /// Back to the initial state (tests).
  @visibleForTesting
  static void reset() => _keyboardActive.value = true;
}
