import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/app_motion.dart';

/// [child] fades and rises in once, when this widget is first built
/// (A12.3: the cards of a new round). Give it a key per round so a new round
/// plays it again. Opacity and a transform only; hits pass through at once.
/// [enabled] false or reduced motion: shown at once.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.enabled = true,
    this.from = const Offset(0, AppMotion.cardsInRise),
    this.duration = AppMotion.cardsIn,
  });

  final Widget child;
  final bool enabled;

  /// Where [child] starts, relative to its place (logical px).
  final Offset from;
  final Duration duration;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _in,
    curve: AppMotion.cardsInCurve,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.enabled || AppMotion.reduce(context)) {
      _in.value = 1;
    } else {
      _in.forward();
    }
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: AnimatedBuilder(
        animation: _curve,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: widget.from * (1 - _curve.value),
          child: child,
        ),
      ),
    );
  }
}

/// A cover that fades away once (A12.3: over the map while the next round's
/// camera resets; the map itself, a platform view, is never faded).
///
/// With [waitFor] the cover stays fully opaque until that future completes
/// (asked after the first frame, so it sees what that frame asked of the
/// map) or [maxWait] passes, whichever comes first, then fades.
class FadingCover extends StatefulWidget {
  const FadingCover({
    super.key,
    required this.color,
    this.borderRadius = BorderRadius.zero,
    this.waitFor,
    this.maxWait = AppMotion.mapCoverMaxWait,
  });

  final Color color;
  final BorderRadius borderRadius;
  final Future<void> Function()? waitFor;
  final Duration maxWait;

  @override
  State<FadingCover> createState() => _FadingCoverState();
}

class _FadingCoverState extends State<FadingCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: AppMotion.mapCover,
    value: 1,
  );

  bool _started = false;
  bool _released = false;
  Timer? _cap;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final wait = widget.waitFor;
    if (wait == null) {
      _release();
      return;
    }
    _cap = Timer(widget.maxWait, _release);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _released) return;
      wait().then((_) => _release(), onError: (_) => _release());
    });
  }

  void _release() {
    if (!mounted || _released) return;
    _released = true;
    _cap?.cancel();
    if (AppMotion.reduce(context)) {
      _out.value = 0;
    } else {
      _out.reverse();
    }
  }

  @override
  void dispose() {
    _cap?.cancel();
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: _out,
          child: DecoratedBox(
            key: const ValueKey('map-cover'),
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: widget.borderRadius,
            ),
          ),
        ),
      ),
    );
  }
}
