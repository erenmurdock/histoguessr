import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import 'film_header.dart';

/// The three show photos (home page photos, never in the game's pool).
enum ShowPhoto {
  sidney('assets/photos/sidney-800.webp', Alignment(0, 0.1)),
  newYork('assets/photos/ny-800.webp', Alignment(0, 0.2)),
  berlin('assets/photos/berlin-800.webp', Alignment(0, -0.1));

  const ShowPhoto(this.asset, this.alignment);

  final String asset;

  /// Part kept when the photo is cropped.
  final Alignment alignment;
}

/// One [ShowPhoto] in the white film frame, filling its box. Decorative.
class ShowPhotoFrame extends StatelessWidget {
  const ShowPhotoFrame({super.key, required this.photo});

  final ShowPhoto photo;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppPageSizes.frameWidth),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.flapSmall),
          child: ColoredBox(
            color: AppColors.dock,
            child: Image.asset(
              photo.asset,
              fit: BoxFit.cover,
              alignment: photo.alignment,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, _, _) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Film strip of the phone setup page (A12.4b, design 01): the show photos
/// run slowly to the left between two rows of holes; with reduced motion
/// they stand still. Decorative.
class FilmPhotoStrip extends StatefulWidget {
  const FilmPhotoStrip({super.key, this.grow = false});

  /// Fills the height it is given (at least its own); the photos grow along.
  final bool grow;

  @override
  State<FilmPhotoStrip> createState() => _FilmPhotoStripState();
}

class _FilmPhotoStripState extends State<FilmPhotoStrip>
    with SingleTickerProviderStateMixin {
  static const double _pitch =
      AppPageSizes.playStripFrameWidth + AppPageSizes.playStripGap;
  static final double _loop = _pitch * ShowPhoto.values.length;

  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: AppMotion.photoStripLoop,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduce(context)) {
      _run.stop();
      _run.value = 0;
    } else if (!_run.isAnimating) {
      _run.repeat();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Enough frames for the window plus one whole loop.
    final count = ((width - AppPageSizes.playStripLeft + _loop) / _pitch)
        .ceil();
    final frames = RepaintBoundary(
      child: Row(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(right: AppPageSizes.playStripGap),
              child: SizedBox(
                width: AppPageSizes.playStripFrameWidth,
                height: AppPageSizes.playStripFrameHeight,
                child: ShowPhotoFrame(
                  photo: ShowPhoto.values[i % ShowPhoto.values.length],
                ),
              ),
            ),
        ],
      ),
    );
    final moving = SizedBox(
      width: count * _pitch,
      height: AppPageSizes.playStripFrameHeight,
      child: AnimatedBuilder(
        animation: _run,
        child: frames,
        builder: (context, child) => Transform.translate(
          offset: Offset(-_run.value * _loop, 0),
          child: child,
        ),
      ),
    );
    return ExcludeSemantics(
      child: IgnorePointer(
        child: ColoredBox(
          color: AppColors.film,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: double.infinity,
              minHeight: AppPageSizes.playStripHeight,
              maxHeight: widget.grow
                  ? double.infinity
                  : AppPageSizes.playStripHeight,
            ),
            child: ClipRect(
              child: Stack(
                children: [
                  const Align(
                    alignment: Alignment.topCenter,
                    child: FilmHoles(height: AppPageSizes.playStripHolesTop),
                  ),
                  const Align(
                    alignment: Alignment.bottomCenter,
                    child: FilmHoles(),
                  ),
                  Positioned(
                    left: AppPageSizes.playStripLeft,
                    top: AppPageSizes.playStripTop,
                    bottom: widget.grow
                        ? AppPageSizes.playStripHeight -
                              AppPageSizes.playStripTop -
                              AppPageSizes.playStripFrameHeight
                        : null,
                    child: widget.grow
                        ? FittedBox(
                            fit: BoxFit.fitHeight,
                            alignment: Alignment.centerLeft,
                            child: moving,
                          )
                        : moving,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
