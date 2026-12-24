import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/card_density.dart';

/// Which screen the wide layout is for: the guess view or the round result.
enum GuessLayoutPhase { guessing, result }

/// Window-height dependent sizes of the wide (two column) guess and round
/// result layouts (A5.4 browser fix).
///
/// The page must never need a vertical scroll down to a window height of
/// [noScrollFrom] (650 px), and "Submit guess" / "Next round" stay visible. As
/// the window gets lower the layout steps through [CardDensity] levels (see
/// there for what each one changes); the photo always shrinks to the height
/// that is left (3:2 is kept). Below [noScrollFrom] the lowest level is used
/// and the page may scroll.
///
/// The level is picked from the table of measured heights below
/// ([_required]): the first level whose right column (plus the top bar and
/// the page padding) fits in the window height. The numbers are measured with
/// the real fonts by `test/features/guess/guess_layout_test.dart`, which also
/// fails when they drift (a card got taller). They include a small margin.
class GuessLayout {
  const GuessLayout._({
    required this.density,
    required this.topPadding,
    required this.bottomPadding,
    required this.photoMaxHeight,
    this.contentHeight = double.infinity,
  });

  /// No limits: the design layout (narrow screens and tall windows).
  const GuessLayout.relaxed()
    : density = CardDensity.normal,
      topPadding = AppSpacing.s20,
      bottomPadding = AppSizes.pagePaddingDesktop,
      photoMaxHeight = double.infinity,
      contentHeight = double.infinity;

  final CardDensity density;
  final double topPadding;
  final double bottomPadding;

  /// Tallest photo that still fits with what sits under it.
  final double photoMaxHeight;

  /// Height of the page content area (window under the top bar minus the
  /// page paddings): the right column is exactly this tall while guessing, so
  /// the revealed hints get what is left under the buttons and scroll inside
  /// it. Infinite when the layout is not height-bound.
  final double contentHeight;

  /// The same layout with the photo sized for the result's hint card (see
  /// `GuessScreen`).
  GuessLayout withPhotoHeight(double photoMaxHeight) => GuessLayout._(
    density: density,
    topPadding: topPadding,
    bottomPadding: bottomPadding,
    photoMaxHeight: photoMaxHeight,
    contentHeight: contentHeight,
  );

  /// Room kept for the revealed hints under the buttons (A5.5 deviation: the
  /// hints sit in the right column): levels other than [CardDensity.tiny] are
  /// only chosen when this much is left. Tiny takes whatever is left.
  static const double hintsReserve = 120;

  /// Least room the hints area keeps when the window is too low (page may
  /// scroll then).
  static const double hintsMinArea = 24;

  /// Extra height for an inline error under the buttons.
  static const double errorExtra = 64;

  /// Height of the right column while guessing, never lower than the buttons
  /// plus [hintsMinArea] (and an inline error).
  double guessingColumnHeight({required bool hasError, bool hasHints = true}) {
    final least =
        _rightColumn[GuessLayoutPhase.guessing]![density]! +
        (hasHints ? density.sectionGap + hintsMinArea : 0) +
        (hasError ? errorExtra : 0);
    return contentHeight.isInfinite || contentHeight < least
        ? least
        : contentHeight;
  }

  /// Smallest photo height (the photo is never narrower than 320 px, 3:2).
  static const double minPhotoHeight = 320 / 1.5;

  /// The top bar is lower from [CardDensity.tight] on.
  bool get denseHeader => density.isTight;

  /// Window heights from which the page must not scroll.
  static const double noScrollFrom = 650;

  // ---- measured constants ---------------------------------------------------

  /// Height of the top bar per level (guess: with the clock pill).
  static double headerHeight(CardDensity d) => switch (d) {
    CardDensity.normal || CardDensity.compact => 84,
    CardDensity.tight || CardDensity.tiny => 64,
  };

  static double topPaddingFor(CardDensity d) => switch (d) {
    CardDensity.normal || CardDensity.compact => AppSpacing.s20,
    CardDensity.tight || CardDensity.tiny => AppSpacing.s12,
  };

  static double bottomPaddingFor(CardDensity d) => switch (d) {
    CardDensity.normal => AppSizes.pagePaddingDesktop,
    CardDensity.compact => AppSpacing.s16,
    CardDensity.tight || CardDensity.tiny => AppSpacing.s12,
  };

  /// Height of the right column per level and phase (see class doc). While
  /// guessing it ends at the "Hint / Submit" row (the hints list is below,
  /// see [hintsReserve]); the result column is whole.
  static const Map<GuessLayoutPhase, Map<CardDensity, double>> _rightColumn = {
    GuessLayoutPhase.guessing: {
      CardDensity.normal: 775,
      CardDensity.compact: 703,
      CardDensity.tight: 655,
      CardDensity.tiny: 530,
    },
    GuessLayoutPhase.result: {
      CardDensity.normal: 847,
      CardDensity.compact: 789,
      CardDensity.tight: 739,
      CardDensity.tiny: 562,
    },
  };

  /// Measured height of the right column (for the drift test).
  static double rightColumnHeight(CardDensity d, GuessLayoutPhase phase) =>
      _rightColumn[phase]![d]!;

  /// Everything under the photo (gap + the tip line / the hints card).
  static double photoExtras(
    CardDensity d,
    GuessLayoutPhase phase, {
    required bool hasHints,
  }) {
    if (phase == GuessLayoutPhase.guessing) {
      // gap + room for two lines of tip text; hidden from tight on. The hints
      // do not touch the photo any more (they live in the right column).
      return d.isTight ? 0 : AppSpacing.s12 + 40;
    }
    if (!hasHints) return 0;
    // The hints card: 3 lines of body (176 px) or, tight, 2 lines (140 px).
    return d.isTight ? AppSpacing.s12 + 141 : AppSpacing.s16 + 178;
  }

  /// Picks the level for a window of [windowHeight] px and derives the rest;
  /// [bodyHeight] is the height under the top bar (for the photo).
  factory GuessLayout.forWindow({
    required double windowHeight,
    required double bodyHeight,
    required bool wide,
    required GuessLayoutPhase phase,
    required bool hasHints,
    CardDensity? force,
  }) {
    if (!wide) return const GuessLayout.relaxed();
    final d = force ?? levelFor(windowHeight, phase);
    final top = topPaddingFor(d);
    final bottom = bottomPaddingFor(d);
    return GuessLayout._(
      density: d,
      topPadding: top,
      bottomPadding: bottom,
      photoMaxHeight:
          bodyHeight - top - bottom - photoExtras(d, phase, hasHints: hasHints),
      contentHeight: bodyHeight - top - bottom,
    );
  }

  /// The least dense level that fits [windowHeight].
  static CardDensity levelFor(double windowHeight, GuessLayoutPhase phase) {
    for (final d in CardDensity.values) {
      final needed =
          headerHeight(d) +
          topPaddingFor(d) +
          _rightColumn[phase]![d]! +
          (phase == GuessLayoutPhase.guessing && d != CardDensity.tiny
              ? d.sectionGap + hintsReserve
              : 0) +
          bottomPaddingFor(d);
      if (windowHeight >= needed) return d;
    }
    return CardDensity.tiny;
  }

  /// Width of the photo column for the available width (3:2 photo, limited by
  /// the height that is left).
  double photoWidth(double available) {
    if (photoMaxHeight.isInfinite) return available;
    const aspect = 3 / 2;
    const minWidth = 320.0;
    final byHeight = photoMaxHeight * aspect;
    return byHeight.clamp(minWidth, double.infinity).clamp(0, available);
  }
}
