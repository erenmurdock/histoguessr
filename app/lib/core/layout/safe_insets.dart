import 'package:flutter/widgets.dart';

import 'safe_insets_stub.dart'
    if (dart.library.js_interop) 'safe_insets_web.dart';

/// Reads the device safe area; replaceable in tests.
typedef SafeInsetsReader = EdgeInsets Function();

/// Merges the device's safe-area insets into `MediaQuery.padding` /
/// `viewPadding`, so `SafeArea`, `Scaffold` and dialogs respect the notch and
/// the home bar on the web too (A9.1a). Where the platform reports its own
/// larger padding it wins. Re-reads on metric changes (rotation).
class SafeInsetsScope extends StatefulWidget {
  const SafeInsetsScope({super.key, required this.child, this.reader});

  final Widget child;

  /// Tests only; defaults to the web reader (zero elsewhere).
  final SafeInsetsReader? reader;

  @override
  State<SafeInsetsScope> createState() => _SafeInsetsScopeState();
}

class _SafeInsetsScopeState extends State<SafeInsetsScope>
    with WidgetsBindingObserver {
  EdgeInsets _insets = EdgeInsets.zero;

  EdgeInsets _read() => (widget.reader ?? readSafeInsets)();

  @override
  void initState() {
    super.initState();
    _insets = _read();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(SafeInsetsScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _insets = _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    final next = _read();
    if (next != _insets && mounted) setState(() => _insets = next);
  }

  static EdgeInsets _max(EdgeInsets a, EdgeInsets b) => EdgeInsets.fromLTRB(
    a.left > b.left ? a.left : b.left,
    a.top > b.top ? a.top : b.top,
    a.right > b.right ? a.right : b.right,
    a.bottom > b.bottom ? a.bottom : b.bottom,
  );

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    if (_insets == EdgeInsets.zero) return widget.child;
    return MediaQuery(
      data: data.copyWith(
        padding: _max(data.padding, _insets),
        viewPadding: _max(data.viewPadding, _insets),
      ),
      child: widget.child,
    );
  }
}
