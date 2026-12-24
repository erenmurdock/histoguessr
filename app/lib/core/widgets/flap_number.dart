import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';

/// Size roles of the flip board (A12.2, `docs/design/pastpin/TASARIM.md`).
enum FlapSize {
  /// Dock year (88 x 128).
  large,

  /// Dock year in a short or narrow window.
  compact,

  /// Phone year: equal columns, 114 high.
  phone,

  /// Phone year in a short window.
  phoneCompact,

  /// Phone year, held sideways.
  phoneTiny,

  /// Score and time over the photo (26 x 36, dark leaves).
  small,

  /// Phone top row (18 x 28, dark leaves).
  phoneSmall,
}

/// Measurements and colours of one [FlapSize].
@immutable
class FlapSpec {
  const FlapSpec({
    required this.leafWidth,
    required this.leafHeight,
    required this.separatorWidth,
    required this.gap,
    required this.radius,
    required this.leafColor,
    required this.textStyle,
    required this.splitColor,
    required this.splitThickness,
    required this.separatorColor,
  });

  /// null = the leaves share the available width equally.
  final double? leafWidth;
  final double leafHeight;
  final double separatorWidth;
  final double gap;
  final double radius;
  final Color leafColor;
  final TextStyle textStyle;
  final Color splitColor;
  final double splitThickness;

  /// Colour of '.' and ':' (they sit on the ground, not on a leaf).
  final Color separatorColor;

  static FlapSpec of(FlapSize size, {Color separatorColor = AppColors.onDock}) {
    const darkSplit = AppColors.onDock;
    return switch (size) {
      FlapSize.large => FlapSpec(
        leafWidth: AppSizes.flapLargeWidth,
        leafHeight: AppSizes.flapLargeHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth,
        gap: AppSizes.flapLargeGap,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapLarge,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitLarge,
        separatorColor: separatorColor,
      ),
      FlapSize.compact => FlapSpec(
        leafWidth: AppSizes.flapCompactWidth,
        leafHeight: AppSizes.flapCompactHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth * 0.73,
        gap: AppSizes.flapLargeGap,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapCompact,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitPhone,
        separatorColor: separatorColor,
      ),
      FlapSize.phone => FlapSpec(
        leafWidth: null,
        leafHeight: AppSizes.flapPhoneHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth,
        gap: AppSizes.flapLargeGap - 1,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapPhone,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitPhone,
        separatorColor: separatorColor,
      ),
      FlapSize.phoneCompact => FlapSpec(
        leafWidth: null,
        leafHeight: AppSizes.flapPhoneCompactHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth * 0.73,
        gap: AppSizes.flapLargeGap - 1,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapPhoneCompact,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitPhone,
        separatorColor: separatorColor,
      ),
      FlapSize.phoneTiny => FlapSpec(
        leafWidth: null,
        leafHeight: AppSizes.flapPhoneTinyHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth * 0.5,
        gap: AppSizes.flapLargeGap - 1,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapPhoneTiny,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitSmall,
        separatorColor: separatorColor,
      ),
      FlapSize.small => FlapSpec(
        leafWidth: AppSizes.flapSmallWidth,
        leafHeight: AppSizes.flapSmallHeight,
        separatorWidth: AppSizes.flapSmallSeparatorWidth,
        gap: AppSizes.flapSmallGap,
        radius: AppRadius.flapSmall,
        leafColor: AppColors.film,
        textStyle: AppTextStyles.flapSmall,
        splitColor: darkSplit.withValues(alpha: AppOpacity.flapSplitOnDark),
        splitThickness: AppSizes.flapSplitSmall,
        separatorColor: separatorColor,
      ),
      FlapSize.phoneSmall => FlapSpec(
        leafWidth: AppSizes.flapPhoneSmallWidth,
        leafHeight: AppSizes.flapPhoneSmallHeight,
        separatorWidth: AppSizes.flapPhoneSmallSeparatorWidth,
        gap: AppSizes.flapSmallGap,
        radius: AppRadius.flapSmall,
        leafColor: AppColors.film,
        textStyle: AppTextStyles.flapPhoneSmall,
        splitColor: darkSplit.withValues(alpha: AppOpacity.flapSplitOnDark),
        splitThickness: AppSizes.flapSplitSmall,
        separatorColor: separatorColor,
      ),
    };
  }
}

/// Characters that take a narrow slot without a leaf.
bool isFlapSeparator(String char) => char == '.' || char == ':' || char == ',';

/// Pads [text] on the left with blank leaves ('' entries) up to [minSlots]
/// leaf slots (separators do not count).
List<String> flapSlots(String text, int minSlots) {
  final chars = text.characters.toList();
  final leaves = chars.where((c) => !isFlapSeparator(c)).length;
  final pad = math.max(0, minSlots - leaves);
  return [for (var i = 0; i < pad; i++) '', ...chars];
}

/// A split-flap number (A12.2): every digit on its own leaf. Only the leaves
/// whose character changed turn (rotateX -88 deg to 0, 220 ms). A change that
/// arrives while a leaf is still turning stops it on the newest value (no
/// queue). With reduced motion nothing turns. The whole board is one
/// Semantics label.
class FlapNumber extends StatefulWidget {
  const FlapNumber({
    super.key,
    required this.text,
    required this.semanticLabel,
    this.size = FlapSize.large,
    this.minSlots = 0,
    this.separatorColor = AppColors.onDock,
  });

  /// Digits and separators, e.g. "1909", "7.590", "0:48".
  final String text;

  /// Leaves shown even when [text] is shorter (blank on the left).
  final int minSlots;
  final FlapSize size;
  final String semanticLabel;
  final Color separatorColor;

  @override
  State<FlapNumber> createState() => _FlapNumberState();
}

class _FlapNumberState extends State<FlapNumber> with TickerProviderStateMixin {
  late List<String> _slots;
  final List<AnimationController> _turns = [];

  @override
  void initState() {
    super.initState();
    _slots = flapSlots(widget.text, widget.minSlots);
    _syncControllers();
  }

  void _syncControllers() {
    while (_turns.length < _slots.length) {
      _turns.add(
        AnimationController(vsync: this, duration: AppSizes.flapTurn, value: 1),
      );
    }
    while (_turns.length > _slots.length) {
      _turns.removeLast().dispose();
    }
  }

  @override
  void didUpdateWidget(FlapNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = flapSlots(widget.text, widget.minSlots);
    if (_listEquals(next, _slots)) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // Leaves are matched from the right (units under units).
    final previous = _slots;
    _slots = next;
    _syncControllers();
    for (var i = 0; i < next.length; i++) {
      final fromRight = next.length - 1 - i;
      final oldIndex = previous.length - 1 - fromRight;
      final before = oldIndex >= 0 ? previous[oldIndex] : '';
      if (before == next[i] || isFlapSeparator(next[i])) continue;
      final turn = _turns[i];
      if (reduce || turn.isAnimating) {
        // Fast changes do not pile up: the leaf shows the newest value.
        turn.stop();
        turn.value = 1;
      } else {
        turn.forward(from: 0);
      }
    }
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    for (final t in _turns) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = FlapSpec.of(
      widget.size,
      separatorColor: widget.separatorColor,
    );
    final children = <Widget>[];
    for (var i = 0; i < _slots.length; i++) {
      if (i > 0) children.add(SizedBox(width: spec.gap));
      final char = _slots[i];
      if (isFlapSeparator(char)) {
        children.add(
          SizedBox(
            width: spec.separatorWidth,
            height: spec.leafHeight,
            child: Center(
              child: Text(
                char,
                style: spec.textStyle.copyWith(color: spec.separatorColor),
                textHeightBehavior: _tight,
              ),
            ),
          ),
        );
        continue;
      }
      final leaf = _FlapLeaf(
        key: ValueKey('flap-leaf-$i'),
        char: char,
        spec: spec,
        turn: _turns[i],
      );
      children.add(
        spec.leafWidth == null
            ? Expanded(child: leaf)
            : SizedBox(width: spec.leafWidth, child: leaf),
      );
    }
    return Semantics(
      label: widget.semanticLabel,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: spec.leafWidth == null
              ? MainAxisSize.max
              : MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

const _tight = TextHeightBehavior(
  applyHeightToFirstAscent: false,
  applyHeightToLastDescent: false,
);

class _FlapLeaf extends StatelessWidget {
  const _FlapLeaf({
    super.key,
    required this.char,
    required this.spec,
    required this.turn,
  });

  final String char;
  final FlapSpec spec;
  final AnimationController turn;

  @override
  Widget build(BuildContext context) {
    final face = SizedBox(
      height: spec.leafHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: spec.leafColor,
          borderRadius: BorderRadius.circular(spec.radius),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  char,
                  style: spec.textStyle,
                  textHeightBehavior: _tight,
                ),
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: SizedBox(
                height: spec.splitThickness,
                width: double.infinity,
                child: ColoredBox(color: spec.splitColor),
              ),
            ),
          ],
        ),
      ),
    );
    return AnimatedBuilder(
      animation: turn,
      child: face,
      builder: (context, child) {
        final t = Curves.easeOut.transform(turn.value);
        if (t >= 1) return child!;
        final angle = (1 - t) * AppSizes.flapStartAngleDegrees * math.pi / 180;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, AppSizes.flapPerspective)
            ..rotateX(angle),
          child: child,
        );
      },
    );
  }
}
