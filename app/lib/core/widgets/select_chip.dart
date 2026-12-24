import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import 'choice_visual.dart';
import 'interactive_surface.dart';

class SelectChip extends StatelessWidget {
  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.subLabel,
    this.multi = false,
    this.role = SurfaceRole.button,
  });

  final String label;
  final String? subLabel;
  final bool selected;

  /// null = disabled.
  final VoidCallback? onTap;

  /// Multi-select chip: announced as a toggle (on/off) instead of "selected".
  final bool multi;

  /// [SurfaceRole.radio] for single-choice groups.
  final SurfaceRole role;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: subLabel == null ? label : '$label $subLabel',
      onTap: onTap,
      role: role,
      selected: multi ? null : selected,
      toggled: multi ? selected : null,
      radius: AppRadius.small,
      builder: (context, hovered) => ChoiceVisual(
        label: label,
        subLabel: subLabel,
        selected: selected,
        hovered: hovered,
        radius: AppRadius.small,
      ),
    );
  }
}
