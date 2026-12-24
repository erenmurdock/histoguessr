import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'choice_visual.dart';
import 'interactive_surface.dart';

class SegmentedOption<T> {
  const SegmentedOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Equal-width single-choice control with radio semantics.
class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final List<SegmentedOption<T>> options;
  final T value;

  /// null = whole control disabled.
  final ValueChanged<T>? onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.s8),
            Expanded(child: _segment(options[i])),
          ],
        ],
      ),
    );
  }

  Widget _segment(SegmentedOption<T> option) {
    final selected = option.value == value;
    return InteractiveSurface(
      semanticLabel: option.label,
      role: SurfaceRole.radio,
      selected: selected,
      radius: AppRadius.button,
      onTap: onChanged == null ? null : () => onChanged!(option.value),
      builder: (context, hovered) => ChoiceVisual(
        label: option.label,
        selected: selected,
        hovered: hovered,
        radius: AppRadius.button,
        expand: true,
      ),
    );
  }
}
