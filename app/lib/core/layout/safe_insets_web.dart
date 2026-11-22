import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

web.HTMLDivElement? _probe;

/// Reads the device's safe-area insets (notch, rounded corners, home bar) from
/// CSS `env(safe-area-inset-*)` through a hidden probe element: Flutter web
/// does not pass them to `MediaQuery.padding` by itself. Needs the viewport
/// meta `viewport-fit=cover` (web/index.html); without it the values are 0.
EdgeInsets readSafeInsets() {
  try {
    var probe = _probe;
    if (probe == null) {
      probe = web.document.createElement('div') as web.HTMLDivElement;
      probe.setAttribute('aria-hidden', 'true');
      probe.style.cssText =
          'position:fixed;left:0;top:0;width:0;height:0;visibility:hidden;'
          'pointer-events:none;'
          'padding:env(safe-area-inset-top,0px) env(safe-area-inset-right,0px) '
          'env(safe-area-inset-bottom,0px) env(safe-area-inset-left,0px);';
      web.document.body?.append(probe);
      _probe = probe;
    }
    final style = web.window.getComputedStyle(probe);
    double px(String v) => double.tryParse(v.replaceAll('px', '')) ?? 0;
    return EdgeInsets.fromLTRB(
      px(style.paddingLeft),
      px(style.paddingTop),
      px(style.paddingRight),
      px(style.paddingBottom),
    );
  } on Object {
    return EdgeInsets.zero;
  }
}
