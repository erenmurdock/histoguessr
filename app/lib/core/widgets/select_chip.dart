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
  });

  final String label;
  final String? subLabel;
  final bool selected;

  /// null = disabled.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: subLabel == null ? label : '$label $subLabel',
      onTap: onTap,
      selected: selected,
      radius: AppRadius.pill,
      builder: (context, hovered) => ChoiceVisual(
        label: label,
        subLabel: subLabel,
        selected: selected,
        hovered: hovered,
        radius: AppRadius.pill,
      ),
    );
  }
}
