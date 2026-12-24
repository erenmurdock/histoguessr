import 'package:flutter/animation.dart';

import '../../core/theme/app_motion.dart';

/// Timeline of the round result sequence (A12.3, <= 1.8 s, one controller;
/// all spans in [AppMotion]):
///
/// * cards fade in ([cards]);
/// * the round score leaves turn left to right from
///   [AppMotion.resultScoreAt] ([scoreTurned]) while the bars fill ([bars]);
/// * the line grows ([line]);
/// * the answer pin falls in and bounces ([reveal] > 0), captions appear;
/// * the total turns to its new value at [AppMotion.resultTotalAt]
///   ([totalTurned]) and "+945" shows beside it.
///
/// [skip] (a tap, Space/Enter) and reduced motion jump to the end and mark
/// the sequence [instant]: flip boards then change without turning.
class ResultAnimation {
  ResultAnimation(TickerProvider vsync)
    : controller = AnimationController(vsync: vsync, duration: total);

  static const Duration total = AppMotion.result;

  final AnimationController controller;

  /// true when the end state was reached without playing (skip, reduced
  /// motion, a restored result).
  bool instant = true;

  late final CurvedAnimation cards = CurvedAnimation(
    parent: controller,
    curve: AppMotion.resultCards,
  );

  late final CurvedAnimation bars = CurvedAnimation(
    parent: controller,
    curve: AppMotion.resultBars,
  );

  late final CurvedAnimation line = CurvedAnimation(
    parent: controller,
    curve: AppMotion.resultLine,
  );

  late final CurvedAnimation reveal = CurvedAnimation(
    parent: controller,
    curve: AppMotion.resultReveal,
  );

  static double _share(Duration d) => d.inMicroseconds / total.inMicroseconds;

  bool get scoreTurned => controller.value >= _share(AppMotion.resultScoreAt);

  bool get totalTurned => controller.value >= _share(AppMotion.resultTotalAt);

  /// The sequence is playing (a skip still has something to do).
  bool get running => controller.isAnimating;

  bool get isDone => controller.isCompleted;

  /// Plays from the start, or jumps to the end when [reduceMotion].
  void start({required bool reduceMotion}) {
    if (reduceMotion) {
      finish();
    } else {
      instant = false;
      controller.forward(from: 0);
    }
  }

  /// Jumps to the end state at once (skip, reduced motion, outside the
  /// result phase, a restored result).
  void finish() {
    instant = true;
    controller.value = 1;
  }

  void dispose() {
    cards.dispose();
    bars.dispose();
    line.dispose();
    reveal.dispose();
    controller.dispose();
  }
}
