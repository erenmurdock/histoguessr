import 'package:flutter/widgets.dart';

/// Role of a frame in a [FilmSlide].
enum FilmSlideRole {
  /// On its place (no slide running).
  resting,

  /// The old round's frame: leaves to the left.
  outgoing,

  /// The next round's frame: comes in from the right.
  incoming,
}

/// Horizontal offset of a frame at slide progress [t] (0..1, already
/// curved): frames move by [distance] (one frame + the gap to the next).
double filmSlideOffset(FilmSlideRole role, double t, double distance) =>
    switch (role) {
      FilmSlideRole.resting => 0,
      FilmSlideRole.outgoing => -t * distance,
      FilmSlideRole.incoming => (1 - t) * distance,
    };

/// One frame of a [FilmSlide]; [key] keeps a frame's element (its photo,
/// its zoom) when it goes from incoming to resting.
class FilmSlideFrame {
  const FilmSlideFrame({
    required this.key,
    required this.role,
    required this.child,
  });

  final Key key;
  final FilmSlideRole role;
  final Widget child;
}

/// Frames of a film strip moving sideways (A12.3 next round): transforms
/// only, every frame in its own [RepaintBoundary], the frames themselves are
/// never rebuilt per animation frame. [distance] = how far a frame moves;
/// null = the slide's own width + [gap].
class FilmSlide extends StatelessWidget {
  const FilmSlide({
    super.key,
    required this.progress,
    required this.frames,
    this.gap = 0,
  });

  final Animation<double> progress;
  final List<FilmSlideFrame> frames;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final distance = box.maxWidth + gap;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final f in frames)
              _SlidingFrame(
                key: f.key,
                role: f.role,
                progress: progress,
                distance: distance,
                child: f.child,
              ),
          ],
        );
      },
    );
  }
}

class _SlidingFrame extends StatelessWidget {
  const _SlidingFrame({
    super.key,
    required this.role,
    required this.progress,
    required this.distance,
    required this.child,
  });

  final FilmSlideRole role;
  final Animation<double> progress;
  final double distance;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final frame = RepaintBoundary(child: child);
    // The same structure for every role: a frame that goes from incoming to
    // resting keeps its element.
    return AnimatedBuilder(
      animation: progress,
      child: frame,
      builder: (context, child) {
        final dx = filmSlideOffset(role, progress.value, distance);
        // The frame that left the strip takes no hits (and no focus).
        return IgnorePointer(
          ignoring: role == FilmSlideRole.outgoing,
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        );
      },
    );
  }
}
