import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Scale of the urgent time chip's pulse at [t] (0..1 of
/// [AppMotion.urgentPulse]): up to [AppMotion.urgentPulseScale] and back.
double urgentPulseScale(double t) {
  final x = t.clamp(0.0, 1.0);
  final up = x < 0.5 ? x * 2 : (1 - x) * 2;
  return 1 + (AppMotion.urgentPulseScale - 1) * Curves.easeOut.transform(up);
}

/// Remaining round time ("1:24") in a yellow box (A12.2): kept apart from
/// the score board so the two numbers never read as one. [urgent] (the last
/// [AppMotion.urgentSeconds], A12.3): marker-coloured, and every new second
/// pulses once (only the colour with reduced motion).
class TimeChip extends StatefulWidget {
  const TimeChip({
    super.key,
    required this.text,
    this.semanticLabel,
    this.urgent = false,
  });

  final String text;
  final String? semanticLabel;
  final bool urgent;

  static const EdgeInsets padding = EdgeInsets.symmetric(
    horizontal: AppSpacing.s10,
    vertical: AppSpacing.s6,
  );

  /// Laid-out width of a chip showing [text].
  static double widthFor(String text) {
    final p = TextPainter(
      text: TextSpan(text: text, style: AppTextStyles.phoneTime),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return p.width + padding.horizontal;
  }

  @override
  State<TimeChip> createState() => _TimeChipState();
}

class _TimeChipState extends State<TimeChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: AppMotion.urgentPulse,
    value: 1,
  );

  @override
  void didUpdateWidget(TimeChip old) {
    super.didUpdateWidget(old);
    if (widget.urgent &&
        widget.text != old.text &&
        !AppMotion.reduce(context)) {
      _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urgent = widget.urgent;
    final chip = Container(
      key: const ValueKey('time-chip-box'),
      padding: TimeChip.padding,
      decoration: BoxDecoration(
        color: urgent ? AppColors.marker : AppColors.accent,
        borderRadius: BorderRadius.circular(AppRadius.flap),
      ),
      child: Text(
        widget.text,
        style: AppTextStyles.phoneTime.copyWith(
          color: urgent ? AppColors.onMarker : AppColors.onAccent,
        ),
        maxLines: 1,
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.semanticLabel ?? widget.text,
      child: AnimatedBuilder(
        animation: _pulse,
        child: chip,
        builder: (context, child) => Transform.scale(
          scale: urgentPulseScale(_pulse.value),
          child: child,
        ),
      ),
    );
  }
}
