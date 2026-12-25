import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';

/// Colour of the keyboard focus ring for the controls below it (A12.4b): on
/// film and navy grounds the default dark ring would not be seen.
class FocusRingGround extends InheritedWidget {
  const FocusRingGround({
    super.key,
    this.color = AppColors.onDock,
    required super.child,
  });

  final Color color;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FocusRingGround>()?.color ??
      AppColors.accentText;

  @override
  bool updateShouldNotify(FocusRingGround oldWidget) =>
      oldWidget.color != color;
}
