import 'package:flutter/widgets.dart';

/// Every duration and curve of the game's motion (A12.3), in one place.
/// With reduced motion ([reduce]) everything jumps to its end at once; only
/// the last-seconds colour of the time chip still changes.
abstract final class AppMotion {
  /// One loop of the photo strip on the phone setup page (A12.4b).
  static const Duration photoStripLoop = Duration(seconds: 40);

  /// true when the platform asks for no animation.
  static bool reduce(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  // ---- flip board ----------------------------------------------------------

  /// One leaf turn (rotateX -88 deg to 0).
  static const Duration flapTurn = Duration(milliseconds: 220);

  /// Fast leaf turn: the year board passing through years at a new round.
  static const Duration flapTurnFast = Duration(milliseconds: 90);

  /// Delay between two leaves of a board that turns left to right.
  static const Duration flapStagger = Duration(milliseconds: 70);

  // ---- next round: film slide ------------------------------------------------

  /// The old frame leaves to the left, the new one comes in from the right.
  static const Duration filmSlide = Duration(milliseconds: 800);
  static const Curve filmSlideCurve = Curves.easeInOutCubic;

  /// The frame goes back when `start_round` failed during the slide.
  static const Duration filmSlideBack = Duration(milliseconds: 400);

  /// A photo that arrives late "develops": dark veil away, contrast up.
  static const Duration develop = Duration(milliseconds: 500);
  static const Curve developCurve = Curves.easeOutCubic;

  /// Contrast of a photo at the start of developing (1 = normal).
  static const double developStartContrast = 0.35;

  /// One pass of the light band over a dark frame waiting for its photo.
  static const Duration filmWaitSweep = Duration(milliseconds: 1600);

  /// Width of that band as a share of the frame width.
  static const double filmWaitSweepWidth = 0.45;

  /// The year board runs through this many years to the new start year.
  static const int yearSpinSteps = 5;
  static const Duration yearSpinStep = Duration(milliseconds: 100);

  /// Cards of the new round (or of the result) fade and rise in.
  static const Duration cardsIn = Duration(milliseconds: 220);
  static const Curve cardsInCurve = Curves.easeOutCubic;
  static const double cardsInRise = 8;

  /// Cover over the map while the next round's camera resets.
  static const Duration mapCover = Duration(milliseconds: 250);

  /// Longest the new-round map cover waits for the map to clear the old
  /// pins, captions and line before it fades anyway (A12.3).
  static const Duration mapCoverMaxWait = Duration(milliseconds: 600);

  // ---- round result sequence (total <= 1.8 s) --------------------------------

  /// Whole sequence; "+945" lingers after it ([gainBadge]).
  static const Duration result = Duration(milliseconds: 1800);
  static const double _resultMs = 1800;

  static Interval _span(double fromMs, double toMs, Curve curve) =>
      Interval(fromMs / _resultMs, toMs / _resultMs, curve: curve);

  /// Result cards fade and rise in.
  static final Interval resultCards = _span(0, 200, Curves.easeOutCubic);

  /// Round score leaves start turning (left to right) at this point.
  static const Duration resultScoreAt = Duration(milliseconds: 150);

  /// "Zaman" / "Konum" bars fill.
  static final Interval resultBars = _span(150, 750, Curves.easeOutCubic);

  /// The line grows from the guess to the answer.
  static final Interval resultLine = _span(700, 1250, Curves.easeOutCubic);

  /// The answer pin drops in (and bounces), captions appear.
  static final Interval resultReveal = _span(1250, 1550, Curves.linear);
  static const Duration resultRevealAt = Duration(milliseconds: 1250);

  /// The total score turns to its new value, "+945" shows.
  static const Duration resultTotalAt = Duration(milliseconds: 1550);

  /// "+945" next to the total: in, held, out (ends about 2.6 s in).
  static const Duration gainBadge = Duration(milliseconds: 1050);
  static const double gainBadgeInShare = 0.15;
  static const double gainBadgeOutShare = 0.4;

  // ---- pins ------------------------------------------------------------------

  /// A pin falls from above onto its point and bounces a little.
  static const Duration pinDrop = Duration(milliseconds: 300);
  static const Curve pinDropCurve = _PinBounce();

  /// Height the pin falls from (logical px).
  static const double pinDropHeight = 28;

  // ---- small motions ---------------------------------------------------------

  /// Last seconds of a timed round: the time chip turns marker-coloured and
  /// pulses once a second.
  static const int urgentSeconds = 10;
  static const Duration urgentPulse = Duration(milliseconds: 200);
  static const double urgentPulseScale = 1.08;

  /// A newly opened hint card slides in.
  static const Duration hintIn = Duration(milliseconds: 220);
  static const double hintInShift = 16;

  // ---- other -----------------------------------------------------------------

  /// Enlarged map (A12.2): grows from its slot over the photo.
  static const Duration mapEnlarge = Duration(milliseconds: 220);
}

/// Falls fast, overshoots the point by a few percent, settles: 0 -> 1 with a
/// small dip past 1 (a pin landing).
class _PinBounce extends Curve {
  const _PinBounce();

  @override
  double transformInternal(double t) {
    const fall = 0.7;
    if (t < fall) {
      final x = t / fall;
      return 1.08 * x * x; // accelerating fall, a little past the point
    }
    final x = (t - fall) / (1 - fall);
    return 1.08 - 0.08 * Curves.easeOut.transform(x);
  }
}
