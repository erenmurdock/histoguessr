import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text_styles.dart';

/// Size roles of the flip board (A12.2, `docs/design/pastpin/TASARIM.md`).
enum FlapSize {
  /// Desktop side panel (year, round score): equal columns; the height
  /// comes from the layout ([FlapNumber.leafHeight]), 120 by default.
  panel,

  /// Phone year: equal columns, 114 high.
  phone,

  /// Phone year in a short window.
  phoneCompact,

  /// Phone year, held sideways.
  phoneTiny,

  /// Boards of the A12.4b pages: equal columns, any [FlapNumber.leafHeight];
  /// gaps and separators follow the height.
  board,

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
    this.splitBehind = false,
  });

  /// The fold line runs behind the digit (A12.4b boards) instead of over it.
  final bool splitBehind;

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

  /// The same leaves in navy, for a board on white (room code, A13.5).
  FlapSpec get navy => FlapSpec(
    leafWidth: leafWidth,
    leafHeight: leafHeight,
    separatorWidth: separatorWidth,
    gap: gap,
    radius: radius,
    leafColor: AppColors.dock,
    textStyle: textStyle.copyWith(color: AppColors.onDock),
    splitColor: AppColors.film,
    splitThickness: splitThickness,
    separatorColor: separatorColor,
    splitBehind: splitBehind,
  );

  /// The same leaves in the marker's colour: the last seconds (A13.6).
  FlapSpec get urgent => FlapSpec(
    leafWidth: leafWidth,
    leafHeight: leafHeight,
    separatorWidth: separatorWidth,
    gap: gap,
    radius: radius,
    leafColor: AppColors.marker,
    textStyle: textStyle.copyWith(color: AppColors.onMarker),
    splitColor: splitColor,
    splitThickness: splitThickness,
    separatorColor: AppColors.danger,
    splitBehind: splitBehind,
  );

  /// [leafHeight] overrides the role's height (equal-column roles only).
  /// The digits are sized from the leaf height for every role: the same
  /// digit-to-leaf ratio ([AppTextStyles.flapDigitShare]) everywhere.
  static FlapSpec of(
    FlapSize size, {
    Color separatorColor = AppColors.onDock,
    double? leafHeight,
  }) {
    final spec = _base(size, separatorColor, leafHeight);
    return FlapSpec(
      leafWidth: spec.leafWidth,
      leafHeight: spec.leafHeight,
      separatorWidth: spec.separatorWidth,
      gap: spec.gap,
      radius: spec.radius,
      leafColor: spec.leafColor,
      textStyle: spec.textStyle.copyWith(
        fontSize: flapFontSize(spec.leafHeight),
        height: 1.0,
      ),
      splitColor: spec.splitColor,
      splitThickness: spec.splitThickness,
      separatorColor: spec.separatorColor,
      splitBehind: spec.splitBehind,
    );
  }

  static FlapSpec _base(
    FlapSize size,
    Color separatorColor,
    double? leafHeight,
  ) {
    const darkSplit = AppColors.onDock;
    return switch (size) {
      FlapSize.panel => FlapSpec(
        leafWidth: null,
        leafHeight: leafHeight ?? AppSizes.flapPanelHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth * 0.6,
        gap: AppSizes.flapLargeGap,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapLarge,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitPhone,
        separatorColor: separatorColor,
      ),
      FlapSize.phone => FlapSpec(
        leafWidth: null,
        leafHeight: leafHeight ?? AppSizes.flapPhoneHeight,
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
        leafHeight: leafHeight ?? AppSizes.flapPhoneCompactHeight,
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
        leafHeight: leafHeight ?? AppSizes.flapPhoneTinyHeight,
        separatorWidth: AppSizes.flapLargeSeparatorWidth * 0.5,
        gap: AppSizes.flapLargeGap - 1,
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapPhoneTiny,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitSmall,
        separatorColor: separatorColor,
      ),
      FlapSize.board => FlapSpec(
        leafWidth: null,
        leafHeight: leafHeight ?? AppSizes.flapPanelHeight,
        separatorWidth:
            (leafHeight ?? AppSizes.flapPanelHeight) *
            AppSizes.flapBoardSeparatorShare,
        gap:
            ((leafHeight ?? AppSizes.flapPanelHeight) *
                    AppSizes.flapBoardGapShare)
                .clamp(AppSizes.flapSmallGap, AppSizes.flapLargeGap),
        radius: AppRadius.flap,
        leafColor: AppColors.flap,
        textStyle: AppTextStyles.flapLarge,
        splitColor: AppColors.flapSplit,
        splitThickness: AppSizes.flapSplitSmall,
        separatorColor: separatorColor,
        splitBehind: true,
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

/// Font size whose digits fill [AppTextStyles.flapDigitShare] of a leaf of
/// [leafHeight] (Barlow Condensed digits are [AppTextStyles.flapCapShare]
/// of the font size high).
double flapFontSize(double leafHeight) =>
    leafHeight * AppTextStyles.flapDigitShare / AppTextStyles.flapCapShare;

/// Moves a digit drawn in a line box of height 1.0 so its ink sits in the
/// middle of the box: the line box puts the baseline at
/// [AppTextStyles.flapBaselineShare] of the font size and the digit is
/// [AppTextStyles.flapCapShare] high above it.
double flapDigitShift(double fontSize) =>
    fontSize *
    (0.5 - (AppTextStyles.flapBaselineShare - AppTextStyles.flapCapShare / 2));

/// Width of a fixed-leaf board ([FlapSize.small], [FlapSize.phoneSmall])
/// showing [text] with the room of [reserve]; null for equal-column roles.
double? flapBoardWidth(String text, FlapSize size, {String reserve = ''}) {
  final spec = FlapSpec.of(size);
  final leafWidth = spec.leafWidth;
  if (leafWidth == null) return null;
  final slots = flapSlots(text, 0, reserve: reserve);
  var width = 0.0;
  for (var i = 0; i < slots.length; i++) {
    if (i > 0) width += spec.gap;
    width += isFlapSeparator(slots[i]) || slots[i] == ' '
        ? spec.separatorWidth
        : leafWidth;
  }
  return width;
}

/// Width of an equal-column board ([FlapSize.panel]) whose leaves are
/// [leafHeight] x [leafAspect] (phone round score: 50 x 70).
double flapPanelBoardWidth(
  String text, {
  required double leafHeight,
  required double leafAspect,
  int minSlots = 0,
  FlapSize size = FlapSize.panel,
}) {
  final spec = FlapSpec.of(size, leafHeight: leafHeight);
  final slots = flapSlots(text, minSlots);
  var width = 0.0;
  for (var i = 0; i < slots.length; i++) {
    if (i > 0) width += spec.gap;
    width += isFlapSeparator(slots[i])
        ? spec.separatorWidth
        : leafHeight * leafAspect;
  }
  return width;
}

/// Characters that take a narrow slot without a leaf.
bool isFlapSeparator(String char) => char == '.' || char == ':' || char == ',';

/// Pads [text] on the left with blank leaves ('' entries) up to [minSlots]
/// leaf slots (separators do not count), or to the room of [reserve], a
/// longer value the board is about to turn to: its separators become ' '
/// slots, so "7" and "2.522" on one board are equally wide.
List<String> flapSlots(String text, int minSlots, {String reserve = ''}) {
  final chars = text.characters.toList();
  final wanted = reserve.characters.toList();
  if (wanted.length > chars.length) {
    return [
      for (final c in wanted.take(wanted.length - chars.length))
        isFlapSeparator(c) ? ' ' : '',
      ...chars,
    ];
  }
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
    this.size = FlapSize.panel,
    this.minSlots = 0,
    this.reserve = '',
    this.separatorColor = AppColors.onDock,
    this.leafHeight,
    this.turnDuration = AppMotion.flapTurn,
    this.stagger = Duration.zero,
    this.blank = false,
    this.animate = true,
    this.navy = false,
    this.urgent = false,
  });

  /// Navy leaves with white text, for a white ground.
  final bool navy;

  /// Leaves in the marker's colour: the last seconds (A13.6).
  final bool urgent;

  /// Length of one leaf turn; [AppMotion.flapTurnFast] for a board that runs
  /// through values quickly (A12.3 year spin): every turn ends before the
  /// next value comes, so no leaf jumps.
  final Duration turnDuration;

  /// > 0: changed leaves start one after another, left to right (A12.3
  /// round score).
  final Duration stagger;

  /// Every slot shows an empty leaf (separators hidden); turning [blank]
  /// off turns the leaves to [text].
  final bool blank;

  /// false: changes show at once (a skipped sequence, a restored result).
  final bool animate;

  /// Overrides the leaf height of an equal-column role ([FlapSize.panel],
  /// the phone roles); the digits follow it.
  final double? leafHeight;

  /// Digits and separators, e.g. "1909", "7.590", "0:48".
  final String text;

  /// Leaves shown even when [text] is shorter (blank on the left).
  final int minSlots;

  /// The value the board ends on: it keeps that value's room from the start,
  /// so nothing moves while it turns ([flapSlots], A12.4d).
  final String reserve;
  final FlapSize size;
  final String semanticLabel;
  final Color separatorColor;

  @override
  State<FlapNumber> createState() => _FlapNumberState();
}

class _FlapNumberState extends State<FlapNumber> with TickerProviderStateMixin {
  late List<String> _slots;
  final List<AnimationController> _turns = [];

  /// What the leaves show: [_slots], or empty leaves while [FlapNumber.blank].
  List<String> get _shown => widget.blank
      ? [for (final c in _slots) isFlapSeparator(c) ? ' ' : '']
      : _slots;

  @override
  void initState() {
    super.initState();
    _slots = flapSlots(widget.text, widget.minSlots, reserve: widget.reserve);
    _syncControllers();
  }

  void _syncControllers() {
    while (_turns.length < _slots.length) {
      _turns.add(
        AnimationController(
          vsync: this,
          duration: widget.turnDuration,
          value: 1,
        ),
      );
    }
    while (_turns.length > _slots.length) {
      _turns.removeLast().dispose();
    }
    for (final t in _turns) {
      t.duration = widget.turnDuration;
    }
  }

  @override
  void didUpdateWidget(FlapNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.blank
        ? [for (final c in _slots) isFlapSeparator(c) ? ' ' : '']
        : _slots;
    _slots = flapSlots(widget.text, widget.minSlots, reserve: widget.reserve);
    _syncControllers();
    final next = _shown;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final instant = reduce || !widget.animate;
    if (instant) {
      // A skipped or restored board: every leaf at rest on its value.
      for (final t in _turns) {
        t.stop();
        t.value = 1;
      }
    }
    if (_listEquals(next, previous)) return;
    if (instant) return;
    // Leaves are matched from the right (units under units).
    var order = 0;
    for (var i = 0; i < next.length; i++) {
      final fromRight = next.length - 1 - i;
      final oldIndex = previous.length - 1 - fromRight;
      final before = oldIndex >= 0 ? previous[oldIndex] : '';
      if (before == next[i] || isFlapSeparator(next[i]) || next[i] == ' ') {
        continue;
      }
      final turn = _turns[i];
      if (turn.isAnimating) {
        // Fast changes do not pile up: the leaf shows the newest value.
        turn.stop();
        turn.value = 1;
      } else if (widget.stagger > Duration.zero && order > 0) {
        // Waits edge-on (invisible) for its turn: the wait is the start of
        // the leaf's own animation, so the turn ends on time even when
        // frames are sparse.
        final wait = widget.stagger * order;
        final total = wait + widget.turnDuration;
        turn.value = 0;
        turn.animateTo(
          1,
          duration: total,
          curve: Interval(wait.inMicroseconds / total.inMicroseconds, 1),
        );
      } else {
        turn.forward(from: 0);
      }
      order++;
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
    final light = FlapSpec.of(
      widget.size,
      separatorColor: widget.separatorColor,
      leafHeight: widget.leafHeight,
    );
    final spec = widget.urgent
        ? light.urgent
        : widget.navy
        ? light.navy
        : light;
    final shift = flapDigitShift(spec.textStyle.fontSize!);
    final children = <Widget>[];
    final shown = _shown;
    for (var i = 0; i < _slots.length; i++) {
      if (i > 0) children.add(SizedBox(width: spec.gap));
      final char = shown[i];
      if (char == ' ') {
        // A separator slot of a blank board: same room, nothing drawn.
        children.add(SizedBox(width: spec.separatorWidth));
        continue;
      }
      if (isFlapSeparator(char)) {
        children.add(
          SizedBox(
            width: spec.separatorWidth,
            height: spec.leafHeight,
            child: Center(
              child: Transform.translate(
                offset: Offset(0, shift),
                child: Text(
                  char,
                  style: spec.textStyle.copyWith(color: spec.separatorColor),
                ),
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
    final fold = Align(
      alignment: Alignment.center,
      child: SizedBox(
        height: spec.splitThickness,
        width: double.infinity,
        child: ColoredBox(color: spec.splitColor),
      ),
    );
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
            if (spec.splitBehind) fold,
            // Line box 1.0 high (< the leaf): only a too narrow leaf
            // scales the digit down; the shift centres its ink.
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Transform.translate(
                  offset: Offset(0, flapDigitShift(spec.textStyle.fontSize!)),
                  child: Text(char, style: spec.textStyle),
                ),
              ),
            ),
            if (!spec.splitBehind) fold,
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

/// A [FlapSize.board] of fixed-width leaves ([leafAspect] x [height]), so a
/// running countdown never changes width; it shrinks only when it would not
/// fit (A12.4b). With [expand] the leaves share the whole width instead.
class FlapBoard extends StatelessWidget {
  const FlapBoard({
    super.key,
    required this.text,
    required this.semanticLabel,
    required this.height,
    this.leafAspect = AppSizes.flapBoardLeafAspect,
    this.expand = false,
    this.minSlots = 0,
    this.animate = true,
  });

  final String text;
  final String semanticLabel;
  final double height;
  final double leafAspect;
  final bool expand;
  final int minSlots;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final board = FlapNumber(
      text: text,
      semanticLabel: semanticLabel,
      size: FlapSize.board,
      leafHeight: height,
      minSlots: minSlots,
      animate: animate,
    );
    if (expand) return board;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: flapPanelBoardWidth(
          text,
          leafHeight: height,
          leafAspect: leafAspect,
          minSlots: minSlots,
          size: FlapSize.board,
        ),
      ),
      child: board,
    );
  }
}
