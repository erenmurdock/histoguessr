import 'app_spacing.dart';

/// How tightly the guess / round result screens pack their cards on a short
/// window (A5.4 browser fix). The wide layout steps through these levels as
/// the window gets lower so the page never needs to scroll (down to a content
/// height of 650 px) and "Submit" / "Next round" stay visible. Level
/// [normal] is the design; each next level is cumulative:
///
/// * [compact]: the explanatory lines under card titles are hidden (this is
///   what the 1440×900 golden shows; the page's bottom padding is 16).
/// * [tight]: spacing shrinks (page padding, card padding, gaps, a lower top
///   bar) and the remaining explanations go (photo tip, "recent periods…",
///   "your guess is … km away"; they stay in Semantics).
/// * [tiny]: sizes shrink (small year digits and score, 40 px step buttons,
///   a 160 px card map, the round score on one line).
///
/// The thresholds that pick a level live in `GuessLayout`
/// (features/guess/guess_layout.dart), measured with the real fonts.
enum CardDensity {
  normal,
  compact,
  tight,
  tiny;

  /// Explanatory lines under card titles are hidden.
  bool get hidesHints => index >= compact.index;

  /// Spacing is reduced, long explanations are hidden.
  bool get isTight => index >= tight.index;

  /// Sizes are reduced.
  bool get isTiny => index >= tiny.index;

  double get cardPadding => switch (this) {
    normal || compact => AppSpacing.s20,
    tight => AppSpacing.s14,
    tiny => AppSpacing.s12,
  };

  /// Gap between two cards / buttons of the right column.
  double get sectionGap => switch (this) {
    normal || compact => AppSpacing.s16,
    tight => AppSpacing.s12,
    tiny => AppSpacing.s8,
  };

  /// Gap between the parts inside a card.
  double get innerGap => switch (this) {
    normal || compact => AppSpacing.s14,
    tight => AppSpacing.s10,
    tiny => AppSpacing.s8,
  };
}
