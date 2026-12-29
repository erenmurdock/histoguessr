import 'dart:async';

import 'package:flutter/material.dart';
import 'package:histoguessr/core/map/geo_point.dart';
import 'package:histoguessr/core/map/guess_map.dart';
import 'package:histoguessr/core/map/map_fit.dart';
import 'package:histoguessr/core/map/map_overlay.dart';
import 'package:histoguessr/core/map/nearest_place.dart';
import 'package:histoguessr/core/map/player_pins.dart';
import 'package:histoguessr/core/map/result_camera.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/theme/app_room_theme.dart';
import 'package:histoguessr/core/theme/app_text_styles.dart';
import 'package:histoguessr/core/widgets/avatar_image.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// When a fake map reports that its style is loaded (A12.3).
enum FakeMapReady {
  /// While it is built (like a map whose style is cached).
  immediate,

  /// Only when the test calls [FakeMapProbe.makeReady].
  manual,
}

/// Records what the card asks of the map and answers for it.
class FakeMapProbe implements GuessMapDelegate {
  FakeMapProbe({
    this.tapPoint = const GeoPoint(41.05, 29.01),
    this.centerPoint = const GeoPoint(39.0, 35.0),
    this.candidates = const [],
    this.ready = FakeMapReady.immediate,
  });

  /// When maps of this probe report ready (A12.3).
  FakeMapReady ready;

  /// Reports the live map as ready ([FakeMapReady.manual]).
  void makeReady() {
    final c = controller;
    if (c != null) c.reportReady(this);
  }

  /// Holds [settled] back while not null and not completed (A12.3: the
  /// new-round cover waits for it).
  Completer<void>? settleGate;
  int settleCalls = 0;

  @override
  Future<void> settled() {
    settleCalls++;
    return settleGate?.future ?? Future<void>.value();
  }

  // The state of the newest fake map (a rebuilt map attaches before the old
  // one is disposed; both use this probe as delegate).
  Object? _liveState;

  /// Where a click on the fake map "lands".
  GeoPoint tapPoint;

  /// What [center] answers.
  GeoPoint? centerPoint;

  /// What [placesNear] answers.
  List<PlaceCandidate> candidates;

  GuessMapConfig? lastConfig;
  int zoomIns = 0;
  int zoomOuts = 0;
  final List<Offset> pans = [];
  final List<GeoPoint> placeQueries = [];

  /// Last values of the result animation (A5.4) and how often it was set.
  double lineProgress = -1;
  double revealProgress = -1;
  int progressCalls = 0;

  @override
  void setResultProgress({required double line, required double reveal}) {
    lineProgress = line;
    revealProgress = reveal;
    progressCalls++;
  }

  /// Camera a map leaves in the controller as it goes away, like the real
  /// map does; null = none.
  GuessCameraSnapshot? cameraOnDispose;

  /// How often the card sent the camera back to its opening view.
  int cameraResets = 0;

  @override
  void resetCamera() => cameraResets++;

  /// The controller of the live fake map (null when none is attached).
  GuessMapController? controller;

  /// How many map instances were created (one platform view per instance).
  int instances = 0;

  /// Where the pins of a room's result went, and their points.
  PlayerPinLayout? playerLayout;
  List<Offset> playerTips = const [];

  /// Every distinct size the map was laid out at (a real map resizes its
  /// canvas each time).
  final List<Size> sizes = [];

  @override
  void zoomIn() => zoomIns++;

  @override
  void zoomOut() => zoomOuts++;

  @override
  void panBy(double dx, double dy) => pans.add(Offset(dx, dy));

  @override
  GeoPoint? center() => centerPoint;

  @override
  Future<List<PlaceCandidate>> placesNear(GeoPoint point) async {
    placeQueries.add(point);
    return candidates;
  }

  /// Use as `WhereCard.mapBuilder`.
  Widget build(
    BuildContext context,
    GuessMapConfig config,
    GuessMapController controller,
  ) => FakeGuessMap(probe: this, config: config, controller: controller);
}

/// Stand-in for the platform-view map: a flat sea-colored box, a tap area and
/// simple markers for the overlay it is given.
class FakeGuessMap extends StatefulWidget {
  const FakeGuessMap({
    super.key,
    required this.probe,
    required this.config,
    required this.controller,
  });

  final FakeMapProbe probe;
  final GuessMapConfig config;
  final GuessMapController controller;

  @override
  State<FakeGuessMap> createState() => _FakeGuessMapState();
}

class _FakeGuessMapState extends State<FakeGuessMap> {
  @override
  void initState() {
    super.initState();
    widget.controller.attach(widget.probe);
    widget.probe.controller = widget.controller;
    widget.probe.instances++;
    widget.probe._liveState = this;
    if (widget.probe.ready == FakeMapReady.immediate) {
      widget.controller.reportReady(widget.probe);
    }
  }

  @override
  void dispose() {
    final camera = widget.probe.cameraOnDispose;
    if (camera != null) widget.controller.savedCamera = camera;
    if (!identical(widget.probe._liveState, this)) {
      super.dispose();
      return;
    }
    widget.probe._liveState = null;
    widget.controller.detach(widget.probe);
    if (identical(widget.probe.controller, widget.controller)) {
      widget.probe.controller = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    widget.probe.lastConfig = widget.config;
    final o = widget.config.overlay;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final sizes = widget.probe.sizes;
        if (sizes.isEmpty || sizes.last != size) sizes.add(size);
        return o.players.isEmpty ? _body(o) : _players(o, size);
      },
    );
  }

  /// The pins of a room's result where the real camera and the real layout
  /// put them (A13.6).
  Widget _players(GuessMapOverlay o, Size size) {
    final style = widget.config.playerStyle;
    final reserved = widget.config.captionReserve;
    final camera = fitPlayerCamera(
      map: size,
      correct: o.correct,
      guesses: o.players.map((p) => p.point),
      padding: widget.config.fitPadding!,
      style: style,
      reserved: reserved,
    );
    final points = unwrapPoints(o.correct, o.players.map((p) => p.point));
    final tips = [
      for (final p in points) projectOnResultCamera(p, camera, size),
    ];
    final first = o.correct == null ? 0 : 1;
    final layout = placePlayerPins(
      map: size,
      style: style,
      correctTip: first == 0 ? null : tips[0],
      correctLabel: o.correctLabel == null
          ? null
          : captionPillSize(o.correctLabel!, fontSize: style.correctLabelSize),
      reserved: reserved?.rectsIn(size) ?? const [],
      pins: [
        for (final (i, p) in o.players.indexed)
          PinToPlace(
            seat: p.seat,
            tip: tips[first + i],
            label: captionPillSize(p.label, fontSize: style.labelSize),
            shortLabel: p.shortLabel == null
                ? null
                : captionPillSize(p.shortLabel!, fontSize: style.labelSize),
            isMe: p.isMe,
          ),
      ],
    );
    widget.probe.playerLayout = layout;
    widget.probe.playerTips = tips;
    Widget label(Rect rect, String text, double size, {Key? key}) =>
        Positioned.fromRect(
          key: key,
          rect: rect,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.textPrimary),
            ),
            child: Text(
              text,
              maxLines: 1,
              style: AppTextStyles.tiny.copyWith(
                fontSize: size,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
    return ColoredBox(
      key: const ValueKey('fake-map'),
      color: AppColors.mapSea,
      child: ExcludeSemantics(
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _FakeLines(
                  from: first == 0 ? null : tips[0],
                  to: tips.sublist(first),
                ),
              ),
            ),
            for (final p in o.players.reversed)
              Positioned.fromRect(
                key: ValueKey('fake-player-${p.seat}'),
                rect: layout.heads[p.seat]!.box,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    width: style.diameter,
                    height: style.diameter,
                    padding: EdgeInsets.all(style.ring),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.isMe ? AppColors.accent : AppColors.surface,
                      border: Border.all(
                        width: style.outline,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    child: AvatarImage(
                      avatarId: p.avatarId,
                      size: style.avatar,
                      ground: AppColors.roundDone,
                    ),
                  ),
                ),
              ),
            if (first == 1)
              Positioned(
                left: tips[0].dx - style.correct.width / 2,
                top: tips[0].dy - style.correct.height,
                child: Icon(
                  LucideIcons.mapPin,
                  key: const ValueKey('fake-correct'),
                  color: AppColors.marker,
                  size: style.correct.height,
                ),
              ),
            for (final p in o.players)
              if (layout.labels[p.seat] case final l?)
                label(
                  l.rect,
                  l.short ? p.shortLabel! : p.label,
                  style.labelSize,
                  key: ValueKey('fake-label-${p.seat}'),
                ),
            if (layout.correctLabel case final r? when o.correctLabel != null)
              label(r, o.correctLabel!, style.correctLabelSize),
          ],
        ),
      ),
    );
  }

  Widget _body(GuessMapOverlay o) {
    return GestureDetector(
      key: const ValueKey('fake-map'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (widget.config.tapEnabled) {
          widget.config.onTap(widget.probe.tapPoint);
        }
      },
      child: ColoredBox(
        color: AppColors.mapSea,
        child: Stack(
          children: [
            if (o.correct != null)
              const Align(
                alignment: Alignment(0.3, -0.2),
                child: _FakePin(
                  key: ValueKey('fake-correct'),
                  fill: AppColors.marker,
                  outline: AppColors.onMarker,
                ),
              ),
            if (o.guess != null)
              Align(
                alignment: const Alignment(-0.2, 0.1),
                // Same colours as the real map (pin_image.dart): yellow with
                // a navy edge while guessing, white with a navy edge in the
                // result.
                child: _FakePin(
                  key: const ValueKey('fake-guess'),
                  fill: o.correct != null
                      ? AppColors.surface
                      : AppColors.accent,
                  outline: AppColors.onAccent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FakeLines extends CustomPainter {
  const _FakeLines({required this.from, required this.to});

  final Offset? from;
  final List<Offset> to;

  @override
  void paint(Canvas canvas, Size size) {
    if (from == null) return;
    final paint = Paint()
      ..color = AppColors.textPrimary
      ..strokeWidth = AppRoomSizes.pinLine;
    for (final t in to) {
      canvas.drawLine(from!, t, paint);
    }
  }

  @override
  bool shouldRepaint(_FakeLines old) => old.from != from || old.to != to;
}

/// A pin icon with a 1 px outline (drawn with four offset shadows).
class _FakePin extends StatelessWidget {
  const _FakePin({super.key, required this.fill, required this.outline});

  final Color fill;
  final Color outline;

  @override
  Widget build(BuildContext context) => Icon(
    LucideIcons.mapPin,
    color: fill,
    size: 28,
    shadows: [
      for (final o in const [
        Offset(1, 0),
        Offset(-1, 0),
        Offset(0, 1),
        Offset(0, -1),
      ])
        Shadow(color: outline, offset: o),
    ],
  );
}
