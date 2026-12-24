import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import 'dom_pointer_stub.dart'
    if (dart.library.js_interop) 'dom_pointer_web.dart';

/// Browser-like `:focus-visible` rule, in one place.
///
/// Flutter's own `FocusHighlightMode` is not enough: on desktop/web a mouse
/// click switches it to `traditional` (only real touch switches to `touch`),
/// so a click would still draw the focus ring. This tracks the last input
/// instead: any pointer press (mouse, touch, stylus) hides focus rings, a
/// navigation key press shows them. Widgets draw their ring only while they
/// have focus AND [keyboardActive] is true; clicking still moves focus, just
/// without a ring.
///
/// What does NOT count as keyboard use (A12.2, found in Chrome: the ring
/// showed up after mouse use, right in the user's screenshots):
/// * modifier and lock keys alone (Shift, Ctrl, Alt, Meta/Windows, Caps
///   Lock, Num Lock, Fn, Print Screen). The Windows screenshot shortcut
///   Win+Shift+S reaches the page as Meta and Shift key-downs, so every
///   screenshot turned the ring on;
/// * keys pressed while Ctrl, Alt or Meta is held (shortcuts such as
///   Ctrl+C), as in Chrome's own `:focus-visible` heuristic;
/// * key events the engine synthesizes to keep its key state in step (the
///   web engine makes them from pointer events' modifier flags and when the
///   window loses focus).
/// Pointer presses are taken from Flutter's pointer router AND, on the web,
/// from the DOM in the capture phase, because a press on a platform view
/// (the MapLibre map) never reaches Flutter.
///
/// Before any input the state is "keyboard" (as browsers do for focus set by
/// script on a fresh page): an autofocused widget shows its ring until the
/// first pointer press, which keeps the first Tab visible for keyboard users.
abstract final class InputModality {
  static final ValueNotifier<bool> _keyboardActive = ValueNotifier<bool>(true);
  static int _users = 0;
  static void Function()? _removeDomListener;

  /// True after the last navigation key press, false after the last pointer
  /// press. Starts true (see the class doc).
  static ValueListenable<bool> get keyboardActive => _keyboardActive;

  /// Widgets that draw a focus ring call this in `initState` and [detach] in
  /// `dispose`. The global input listeners exist only while at least one
  /// such widget is alive (so nothing leaks between app/test lifetimes).
  static void attach() {
    if (_users++ == 0) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
      HardwareKeyboard.instance.addHandler(_onKey);
      _removeDomListener = listenDomPointerDown(pointerPressed);
    }
  }

  static void detach() {
    if (--_users == 0) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
      HardwareKeyboard.instance.removeHandler(_onKey);
      _removeDomListener?.call();
      _removeDomListener = null;
    }
  }

  /// A pointer went down somewhere (Flutter or the DOM).
  @visibleForTesting
  static void pointerPressed() => _keyboardActive.value = false;

  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) pointerPressed();
  }

  static bool _onKey(KeyEvent event) {
    if (countsAsKeyboardUse(event, HardwareKeyboard.instance)) {
      _keyboardActive.value = true;
    }
    return false; // never consumes the event
  }

  static final Set<LogicalKeyboardKey> _nonNavigationKeys = {
    LogicalKeyboardKey.shift,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.control,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.alt,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.altGraph,
    LogicalKeyboardKey.meta,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.superKey,
    LogicalKeyboardKey.hyper,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.numLock,
    LogicalKeyboardKey.scrollLock,
    LogicalKeyboardKey.fn,
    LogicalKeyboardKey.fnLock,
    LogicalKeyboardKey.printScreen,
  };

  /// Whether [event] switches focus rings on: a real (not synthesized) key
  /// down that is not a modifier/lock key and not part of a Ctrl / Alt /
  /// Meta shortcut ([keyboard] gives the held modifiers).
  @visibleForTesting
  static bool countsAsKeyboardUse(KeyEvent event, HardwareKeyboard keyboard) {
    if (event is! KeyDownEvent) return false;
    if (event.synthesized) return false;
    if (_nonNavigationKeys.contains(event.logicalKey)) return false;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return false;
    }
    return true;
  }

  /// Back to the initial state (tests).
  @visibleForTesting
  static void reset() => _keyboardActive.value = true;
}
