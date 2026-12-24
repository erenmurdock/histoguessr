import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_opacity.dart';

/// Colour matrix of a photo [t] (0..1) into developing: contrast from
/// [AppMotion.developStartContrast] up to normal (identity at 1).
List<double> developMatrix(double t) {
  final c =
      AppMotion.developStartContrast +
      (1 - AppMotion.developStartContrast) * t.clamp(0.0, 1.0);
  final o = 128 * (1 - c);
  return [
    c, 0, 0, 0, o, //
    0, c, 0, 0, o, //
    0, 0, c, 0, o, //
    0, 0, 0, 1, 0, //
  ];
}

/// Builds the photo from the image that is shown now.
typedef DevelopingPhotoBuilder = Widget Function(
  BuildContext context,
  ImageProvider shown,
);

/// A photo that "develops" (A12.3). Both the light [preview] (thumb) and the
/// full [image] are requested at the same time; while neither is decoded the
/// frame stays dark ([AppColors.film]) with a faint light band passing over
/// it ([FilmWaitSweep]). The first one that arrives late develops: the veil
/// fades and the contrast rises over [AppMotion.develop]. When the preview
/// came first, the full image takes its place as soon as it is decoded (it
/// comes from the image cache in the same frame, so there is no blank
/// frame). A photo that is already there shows at once. No blur. With
/// reduced motion or [enabled] false the photo shows as soon as it is ready
/// (and the band stands still). The structure never changes, so the photo
/// keeps its element.
class DevelopingPhoto extends StatefulWidget {
  const DevelopingPhoto({
    super.key,
    required this.image,
    this.preview,
    this.child,
    this.builder,
    this.enabled = true,
  }) : assert(
         (child == null) != (builder == null),
         'Give either child or builder.',
       );

  final ImageProvider image;

  /// A light version of [image] (same aspect ratio), shown until [image] is
  /// decoded.
  final ImageProvider? preview;

  /// The photo, when it does not depend on the image shown.
  final Widget? child;

  /// The photo built from the image shown now ([preview] or [image]).
  final DevelopingPhotoBuilder? builder;
  final bool enabled;

  @override
  State<DevelopingPhoto> createState() => _DevelopingPhotoState();
}

class _DevelopingPhotoState extends State<DevelopingPhoto>
    with SingleTickerProviderStateMixin {
  late final AnimationController _develop = AnimationController(
    vsync: this,
    duration: AppMotion.develop,
    value: 0,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _develop,
    curve: AppMotion.developCurve,
  );
  final GlobalKey _childKey = GlobalKey();
  final _Watch _full = _Watch();
  final _Watch _preview = _Watch();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _resolveAll();
    }
  }

  @override
  void didUpdateWidget(DevelopingPhoto old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image || old.preview != widget.preview) {
      _develop.value = 0;
      _resolveAll();
    }
  }

  /// Both requests go out together (no request for any other round).
  void _resolveAll() {
    _full.stop();
    _preview.stop();
    final config = createLocalImageConfiguration(context);
    _full.start(
      widget.image,
      config,
      onReady: (sync) {
        _preview.stop();
        if (mounted) setState(() {});
        _arrived(instant: sync);
      },
      onError: () {
        _preview.stop();
        if (mounted) setState(() {});
        _arrived(instant: true);
      },
    );
    final preview = widget.preview;
    if (preview != null && !_full.ready) {
      _preview.start(
        preview,
        config,
        onReady: (sync) {
          if (_full.ready) return;
          if (mounted) setState(() {});
          _arrived(instant: sync);
        },
        // A failed preview changes nothing: the full image is still coming.
        onError: () {},
      );
    }
  }

  void _arrived({required bool instant}) {
    if (!mounted || _develop.value >= 1 || _develop.isAnimating) return;
    final now = instant || !widget.enabled || AppMotion.reduce(context);
    if (now) {
      _develop.value = 1;
    } else {
      _develop.forward(from: 0);
    }
  }

  ImageProvider get _shown {
    final preview = widget.preview;
    if (_full.ready || preview == null || !_preview.ready) return widget.image;
    return preview;
  }

  @override
  void dispose() {
    _full.stop();
    _preview.stop();
    _develop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.child ?? widget.builder!(context, _shown);
    final waiting = !_full.ready && !_preview.ready;
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: _curve,
          child: KeyedSubtree(key: _childKey, child: photo),
          // The colour filter (a layer of its own) exists only while the
          // photo develops: at rest the photo paints exactly as without
          // this widget. The global key keeps the photo's element when the
          // filter comes and goes.
          builder: (context, child) => _develop.isAnimating
              ? ColorFiltered(
                  colorFilter: ColorFilter.matrix(developMatrix(_curve.value)),
                  child: child,
                )
              : child!,
        ),
        IgnorePointer(
          child: ExcludeSemantics(
            child: FadeTransition(
              opacity: ReverseAnimation(_curve),
              child: ColoredBox(
                key: const ValueKey('develop-veil'),
                color: AppColors.film,
                child: waiting && widget.enabled ? const FilmWaitSweep() : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One image request: listens until the first frame (or an error).
class _Watch {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool ready = false;

  void start(
    ImageProvider image,
    ImageConfiguration config, {
    required void Function(bool sync) onReady,
    required VoidCallback onError,
  }) {
    stop();
    ready = false;
    final stream = image.resolve(config);
    var resolving = true;
    final listener = ImageStreamListener(
      (_, sync) {
        if (ready) return;
        ready = true;
        onReady(sync || resolving);
      },
      onError: (_, _) {
        if (ready) return;
        ready = true;
        onError();
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
    resolving = false;
  }

  void stop() {
    final s = _stream;
    final l = _listener;
    if (s != null && l != null) s.removeListener(l);
    _stream = null;
    _listener = null;
  }
}

/// A faint light band that slowly crosses a dark frame while its photo is
/// on the way (A12.3), so the frame never stands plain black. With reduced
/// motion the band stands still in the middle.
class FilmWaitSweep extends StatefulWidget {
  const FilmWaitSweep({super.key});

  @override
  State<FilmWaitSweep> createState() => _FilmWaitSweepState();
}

class _FilmWaitSweepState extends State<FilmWaitSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pass = AnimationController(
    vsync: this,
    duration: AppMotion.filmWaitSweep,
    value: 0.5,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduce(context)) {
      _pass
        ..stop()
        ..value = 0.5;
    } else if (!_pass.isAnimating) {
      _pass.repeat();
    }
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('film-wait-sweep'),
          painter: _SweepPainter(_pass),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final band = size.width * AppMotion.filmWaitSweepWidth;
    // The band enters at the left edge and leaves at the right one.
    final centre = -band / 2 + (size.width + band) * t.value;
    final light = AppColors.onDock.withValues(alpha: AppOpacity.filmWaitSweep);
    final clear = AppColors.onDock.withValues(alpha: 0);
    final rect = Rect.fromLTWH(centre - band / 2, 0, band, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: [clear, light, clear])
            .createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}
