import 'package:flutter/animation.dart';

/// Timeline of the round result animation (A5.4), one controller:
///
/// * 0–600 ms: score counts up, progress bars fill ([score]);
/// * 300–1100 ms: the dashed line grows from the guess to the answer
///   ([line], easeOutCubic, 800 ms; the camera fit starts at the beginning);
/// * 1100–1350 ms: the answer pin drops in, captions and the distance label
///   fade in ([reveal]).
///
/// With reduced motion everything jumps to its final value at once.
class ResultAnimation {
  ResultAnimation(TickerProvider vsync)
    : controller = AnimationController(vsync: vsync, duration: total);

  static const Duration total = Duration(milliseconds: 1350);
  static const double _ms = 1350;

  final AnimationController controller;

  late final CurvedAnimation score = CurvedAnimation(
    parent: controller,
    curve: const Interval(0, 600 / _ms, curve: Curves.easeOutCubic),
  );

  late final CurvedAnimation line = CurvedAnimation(
    parent: controller,
    curve: const Interval(300 / _ms, 1100 / _ms, curve: Curves.easeOutCubic),
  );

  late final CurvedAnimation reveal = CurvedAnimation(
    parent: controller,
    curve: const Interval(1100 / _ms, 1, curve: Curves.easeOutCubic),
  );

  bool get isDone => controller.isCompleted;

  /// Plays from the start, or jumps to the end when [reduceMotion].
  void start({required bool reduceMotion}) {
    if (reduceMotion) {
      controller.value = 1;
    } else {
      controller.forward(from: 0);
    }
  }

  /// Stops and shows the finished state (used outside the result phase).
  void finish() => controller.value = 1;

  void dispose() {
    score.dispose();
    line.dispose();
    reveal.dispose();
    controller.dispose();
  }
}
