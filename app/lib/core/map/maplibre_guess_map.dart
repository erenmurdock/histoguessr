import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'caption_layout.dart';
import 'geo_point.dart';
import 'guess_map.dart';
import 'map_config.dart';
import 'map_layering.dart';
import 'map_overlay.dart';
import 'map_style.dart';
import 'mercator_line.dart';
import 'nearest_place.dart';
import 'opening_camera.dart';
import 'pin_drop.dart';
import 'pin_image.dart';
import 'player_pin_image.dart';
import 'player_pins.dart';
import 'result_camera.dart';
import 'pmtiles_protocol_stub.dart'
    if (dart.library.js_interop) 'pmtiles_protocol_web.dart';

/// The self-hosted MapLibre GL JS build (A10.7) instead of the plugin's
/// default CDN (unpkg). Must run before the first [MapLibreMap] is built
/// (later assignments have no effect once the library is on the page); called
/// from every [MapLibreGuessMap], so it is idempotent. Ignored off the web.
const MapLibreJsSource mapLibreWebSource = MapLibreJsSource.urls(
  scriptUrl: mapLibreVendorScriptUrl,
  styleUrl: mapLibreVendorStyleUrl,
);

void configureMapLibreWebSource() {
  MapLibreMap.webLibrarySource = mapLibreWebSource;
}

/// The real map behind [GuessMapBuilder]: MapLibre GL (maplibre_gl 0.28.0).
///
/// Source: OpenFreeMap "Liberty" by default (`MAP_STYLE_URL`), own PMTiles as
/// the fallback (`MAP_SOURCE=pmtiles`, see map_config.dart). POI layers are
/// hidden, place names follow the app language, the pin and result markers
/// are map symbols (they follow the camera). Attribution is always visible.
class MapLibreGuessMap extends StatefulWidget {
  const MapLibreGuessMap({
    super.key,
    required this.config,
    required this.controller,
  });

  final GuessMapConfig config;
  final GuessMapController controller;

  /// Use as `WhereCard.mapBuilder`.
  static Widget builder(
    BuildContext context,
    GuessMapConfig config,
    GuessMapController controller,
  ) => MapLibreGuessMap(config: config, controller: controller);

  @override
  State<MapLibreGuessMap> createState() => _MapLibreGuessMapState();
}

class _MapLibreGuessMapState extends State<MapLibreGuessMap>
    with SingleTickerProviderStateMixin
    implements GuessMapDelegate {
  /// Liberty POI layers to hide (shops, bus stops, ...). Place, road and
  /// water names stay.
  static const _hiddenLayerPrefixes = ['poi_'];

  /// Layers whose features are place labels (Liberty `label_*`, own style
  /// `places-*`).
  static const _placeLayerPrefixes = ['label_', 'places-'];

  static const _ringSource = 'where-ring-src';
  static const _ringFill = 'where-ring-fill';
  static const _ringLine = 'where-ring-line';
  static const _lineSource = 'where-line-src';
  static const _lineLayer = 'where-line';
  static const _lineHaloLayer = 'where-line-halo';
  static const _fitPadding = 48.0;
  static const _queryBox = 96.0;

  final MapSource _source = resolveMapSource();
  late final Future<String> _style = _prepare();

  MapLibreMapController? _map;
  bool _styleReady = false;
  String? _error;

  List<String> _placeLayerIds = const [];
  Symbol? _guessSymbol;
  Symbol? _correctSymbol;
  Symbol? _guessLabelSymbol;
  Symbol? _correctLabelSymbol;
  Symbol? _distanceSymbol;
  int _imageCounter = 0;

  // Result animation (A5.4): how much of the line is drawn, how far the
  // answer pin and captions have appeared. Only the newest values matter, so
  // updates are coalesced (_progressQueued).
  double _lineProgress = 1;
  double _reveal = 1;
  bool _progressQueued = false;

  // Operations on the map run one after another so a fast second click or
  // update never interleaves with the previous one.
  Future<void> _queue = Future.value();

  void _enqueue(Future<void> Function() op) {
    _queue = _queue.then((_) async {
      try {
        await op();
      } catch (e) {
        if (mounted) setState(() => _error = '$e');
      }
    });
  }

  // The opening view follows the map's size until the player moves the map
  // or sets a pin (R1).
  final OpeningWatch _opening = OpeningWatch();
  Size? _laidOut;

  GuessCameraSnapshot? get _cameraNow {
    final c = _map?.cameraPosition;
    return c == null
        ? null
        : GuessCameraSnapshot(
            GeoPoint(c.target.latitude, c.target.longitude),
            c.zoom,
          );
  }

  /// The map may still open anew: a game without a region, no pin, no result.
  bool get _opensOnWorld {
    final c = widget.config;
    return c.worldCamera != null &&
        c.initialBounds == null &&
        !c.overlay.isResult &&
        c.overlay.guess == null;
  }

  void _onLayout(Size size) {
    if (size == _laidOut) return;
    final first = _laidOut == null;
    _laidOut = size;
    if (first || !_styleReady || !_opensOnWorld) return;
    // The map itself still has its old size here.
    if (!_opening.untouched(_cameraNow)) return;
    _opening.expect();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _enqueue(() async {
        // The browser gives the map's element its new size a little after
        // this layout. Until then MapLibre holds the zoom to the old height
        // (never higher than the world), so a map that got smaller has to be
        // asked again.
        for (var i = 0; i < _refitTries; i++) {
          if (!mounted || size != _laidOut) return; // a newer size follows
          if (!_opensOnWorld) return _opening.left();
          if (kIsWeb) _map?.forceResizeWebMap();
          await _moveToInitial(animate: false);
          if (!mounted) return;
          if (_opening.untouched(widget.config.worldCamera?.call(size))) return;
          _opening.expect();
          await Future<void>.delayed(_refitPause);
        }
        _opening.opened(_cameraNow);
      });
    });
  }

  static const int _refitTries = 20;
  static const Duration _refitPause = Duration(milliseconds: 30);

  @override
  void initState() {
    super.initState();
    configureMapLibreWebSource();
    _lineProgress = widget.controller.resultLineProgress;
    _reveal = widget.controller.resultReveal;
    widget.controller.attach(this);
  }

  @override
  void didUpdateWidget(MapLibreGuessMap old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller.detach(this);
      widget.controller.attach(this);
      if (_styleReady) widget.controller.reportReady(this);
    }
    if (!_styleReady) return;
    if (old.config.languageCode != widget.config.languageCode) {
      _enqueue(_applyLanguage);
    }
    if (old.config.initialBounds != widget.config.initialBounds) {
      _enqueue(() => _moveToInitial(animate: true));
    }
    _enqueue(_syncOverlay);
  }

  @override
  void dispose() {
    _map?.removeListener(_onCameraChanged);
    _drop.dispose();
    final camera = _map?.cameraPosition;
    if (_styleReady && camera != null) {
      widget.controller.savedCamera = GuessCameraSnapshot(
        GeoPoint(camera.target.latitude, camera.target.longitude),
        camera.zoom,
      );
    }
    _captionFallback?.cancel();
    widget.controller.detach(this);
    super.dispose();
  }

  Future<String> _prepare() async {
    switch (_source) {
      case MapSource.openfreemap:
        if (mapStyleUrl.isEmpty) {
          throw StateError(
            'MAP_STYLE_URL is not set. Pass the OpenFreeMap style address '
            'with --dart-define=MAP_STYLE_URL=... (see CLAUDE.md), or use '
            '--dart-define=MAP_SOURCE=pmtiles with MAP_PMTILES_URL.',
          );
        }
        return mapStyleUrl;
      case MapSource.pmtiles:
        if (mapPmtilesUrl.isEmpty) {
          throw StateError('MAP_PMTILES_URL is not set (--dart-define).');
        }
        if (kIsWeb) {
          await MapLibreMap.ensureWebLibraryLoaded();
          await registerPmTilesProtocol(mapPmtilesUrl);
        }
        return loadMapStyle();
    }
  }

  // ---- style loaded -------------------------------------------------------

  void _onStyleLoaded() {
    _enqueue(() async {
      final c = _map;
      if (c == null || _styleReady) return;

      final ids = (await c.getLayerIds()).cast<String>();
      _placeLayerIds = [
        for (final id in ids)
          if (_placeLayerPrefixes.any(id.startsWith)) id,
      ];
      for (final id in ids) {
        if (_hiddenLayerPrefixes.any(id.startsWith)) {
          await c.setLayerVisibility(id, false);
        }
      }
      if (_source == MapSource.openfreemap) await _applyLanguage();

      for (final kind in PinKind.values) {
        _pinPngs[kind] = await buildPinPng(kind: kind);
      }
      await c.addImage('pin-guess', _pinPngs[PinKind.guess]!, false, 2);
      await c.addImage(
        'pin-guess-result',
        _pinPngs[PinKind.guessResult]!,
        false,
        2,
      );
      await c.addImage('pin-correct', _pinPngs[PinKind.correct]!, false, 2);

      // Pins and captions must overlap freely (a caption sits right above its
      // pin, the distance pill on the line).
      await c.setSymbolIconAllowOverlap(true);
      await c.setSymbolIconIgnorePlacement(true);

      // The line layers go BELOW the symbol layer (A5.4): captions and pins
      // are always on top of the line, the line never runs through a label.
      final symbolLayerIds = c.symbolManager?.layerIds;
      final belowSymbols =
          (!MapLayering.lineBelowSymbols ||
              symbolLayerIds == null ||
              symbolLayerIds.isEmpty)
          ? null
          : symbolLayerIds.first;
      await c.addGeoJsonSource(_lineSource, _emptyCollection);
      await c.addLineLayer(
        _lineSource,
        _lineHaloLayer,
        LineLayerProperties(
          lineColor: colorToHex(AppColors.resultLineHalo),
          lineOpacity: AppOpacity.resultLineHalo,
          lineWidth: AppSizes.resultLineHaloWidth,
          lineCap: 'round',
        ),
        belowLayerId: belowSymbols,
      );
      await c.addLineLayer(
        _lineSource,
        _lineLayer,
        LineLayerProperties(
          lineColor: colorToHex(AppColors.resultLine),
          lineWidth: AppSizes.resultLineWidth,
          lineDasharray: const [
            AppSizes.resultLineDash,
            AppSizes.resultLineGap,
          ],
        ),
        belowLayerId: belowSymbols,
      );
      await c.addGeoJsonSource(_ringSource, _emptyCollection);
      await c.addFillLayer(
        _ringSource,
        _ringFill,
        FillLayerProperties(
          fillColor: colorToHex(AppColors.accent),
          fillOpacity: widget.config.ringStyle?.fillOpacity ?? AppOpacity.halo,
        ),
        belowLayerId: _lineHaloLayer,
      );
      await c.addLineLayer(
        _ringSource,
        _ringLine,
        LineLayerProperties(
          lineColor: colorToHex(AppColors.accentText),
          lineWidth: widget.config.ringStyle?.lineWidth ?? 2,
        ),
        belowLayerId: _lineHaloLayer,
      );

      _styleReady = true;
      final saved = widget.controller.savedCamera;
      if (saved != null) {
        // A previous map instance (card <-> enlarged panel) left its camera.
        widget.controller.savedCamera = null;
        await c.moveCamera(
          CameraUpdate.newLatLngZoom(_latLng(saved.center), saved.zoom),
        );
      } else {
        await _moveToInitial(animate: false);
      }
      await _syncOverlay();
      // Style, language and overlay are in place: the card's loading cover
      // goes and taps start to count (A12.3).
      if (mounted) widget.controller.reportReady(this);
    });
  }

  @override
  Future<void> settled() async {
    // Everything asked so far has run once the queue is empty; then two
    // frames so the map has drawn that state (A12.3: the new-round cover).
    var seen = _queue;
    while (true) {
      await seen;
      if (identical(seen, _queue)) break;
      seen = _queue;
    }
    if (!mounted) return;
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
  }

  Future<void> _applyLanguage() async {
    // Place names: name:<lang> -> name:latin -> name (maplibre_gl guide).
    await _map?.setMapLanguage(widget.config.languageCode);
  }

  // ---- camera --------------------------------------------------------------

  LatLng _latLng(GeoPoint p) => LatLng(p.lat, p.lng);

  LatLngBounds _bounds(MapBounds b) => LatLngBounds(
    southwest: LatLng(b.south, b.west),
    northeast: LatLng(b.north, b.east),
  );

  // Camera animations (the result fit) are asynchronous: place labels can be
  // read only once the camera has stopped and the labels are drawn, else the
  // query sees the old view (A5.4: that is why guess pin captions had no
  // place name). onMapIdle completes the waiter; placesNear waits for it.
  Completer<void>? _idleWaiter;

  void _cameraStarted() {
    if (_idleWaiter == null || _idleWaiter!.isCompleted) {
      _idleWaiter = Completer<void>();
    }
  }

  void _onMapIdle() {
    final w = _idleWaiter;
    if (w != null && !w.isCompleted) w.complete();
    if (widget.config.captionReserve != null &&
        widget.config.overlay.isResult) {
      _enqueue(_layoutCaptions);
    }
  }

  // ---- everybody's guesses (A13.6) -------------------------------------------
  //
  // Nothing here is created or asked of the map while [GuessMapOverlay.players]
  // is empty: the single player's map is exactly the one of A12.3.

  static const _playerSource = 'room-lines-src';
  static const _playerLines = 'room-lines';
  static const _playerLeaders = 'room-leaders';
  static const _playerDots = 'room-dots';

  bool _playerLayers = false;

  /// Avatar images already given to the map.
  final Set<String> _playerImages = {};

  final Map<int, _PlayerSymbols> _players = {};

  /// Size of the map the camera was last fitted for.
  Size? _playersFittedFor;

  static String _pinImageName(PlayerPin p, {required bool pointer}) =>
      'avatar-${p.avatarId}'
      '${p.isMe ? '-me' : ''}${p.faded ? '-left' : ''}${pointer ? '' : '-disc'}';

  Future<void> _addPlayerLayers(MapLibreMapController c) async {
    if (_playerLayers) return;
    _playerLayers = true;
    final below = c.symbolManager?.layerIds.firstOrNull;
    await c.addGeoJsonSource(_playerSource, _emptyCollection);
    await c.addLineLayer(
      _playerSource,
      _playerLines,
      const LineLayerProperties(
        lineColor: ['get', 'color'],
        lineWidth: ['get', 'width'],
        lineDasharray: [AppRoomSizes.pinLineDash, AppRoomSizes.pinLineGap],
      ),
      belowLayerId: below,
      filter: [
        '==',
        ['get', 'kind'],
        'line',
      ],
    );
    await c.addLineLayer(
      _playerSource,
      _playerLeaders,
      LineLayerProperties(
        lineColor: colorToHex(AppColors.textPrimary),
        lineWidth: AppRoomSizes.pinLeaderWidth,
      ),
      belowLayerId: below,
      filter: [
        '==',
        ['get', 'kind'],
        'leader',
      ],
    );
    await c.addCircleLayer(
      _playerSource,
      _playerDots,
      CircleLayerProperties(
        circleColor: colorToHex(AppColors.surface),
        circleRadius: AppRoomSizes.pinDotRadius,
        circleStrokeColor: colorToHex(AppColors.textPrimary),
        circleStrokeWidth: AppRoomSizes.pinLeaderWidth,
      ),
      belowLayerId: below,
      filter: [
        '==',
        ['get', 'kind'],
        'dot',
      ],
    );
  }

  Future<void> _addPlayerImage(
    MapLibreMapController c,
    PlayerPin pin, {
    required bool pointer,
  }) async {
    final name = _pinImageName(pin, pointer: pointer);
    if (!_playerImages.add(name)) return;
    await c.addImage(
      name,
      await buildPlayerPinPng(
        avatarId: pin.avatarId,
        style: widget.config.playerStyle,
        isMe: pin.isMe,
        faded: pin.faded,
        pointer: pointer,
      ),
      false,
      2,
    );
  }

  /// A small label of the room's result map.
  Future<({String name, Size size})> _playerLabel(
    MapLibreMapController c,
    String text, {
    required bool isMe,
  }) async {
    final pill = await buildPillPng(
      text,
      textColor: isMe ? AppColors.onAccent : AppColors.textPrimary,
      fillColor: isMe ? AppColors.accent : AppColors.surface,
      borderColor: AppColors.textPrimary,
      borderWidth: AppRoomSizes.pinLabelBorder,
      fontSize: widget.config.playerStyle.labelSize,
    );
    final name = 'caption-${_imageCounter++}';
    await c.addImage(name, pill.bytes, false, 2);
    return (name: name, size: pill.size);
  }

  /// Replaces the avatars and labels; they stay invisible until
  /// [_layoutPlayers] has placed them.
  Future<void> _syncPlayers(MapLibreMapController c, GuessMapOverlay o) async {
    for (final s in _players.values) {
      await c.removeSymbol(s.head);
      await c.removeSymbol(s.label);
    }
    _players.clear();
    if (o.players.isEmpty) {
      if (_playerLayers) {
        await c.setGeoJsonSource(_playerSource, _emptyCollection);
      }
      return;
    }
    await _addPlayerLayers(c);
    final points = unwrapPoints(o.correct, o.players.map((p) => p.point));
    final first = o.correct == null ? 0 : 1;
    for (final (i, p) in o.players.indexed) {
      await _addPlayerImage(c, p, pointer: true);
      final whole = await _playerLabel(c, p.label, isMe: p.isMe);
      final short = p.shortLabel == null
          ? null
          : await _playerLabel(c, p.shortLabel!, isMe: p.isMe);
      final at = points[first + i];
      SymbolOptions hidden(String image, int z) => _pinSymbol(
        _latLng(at),
        image,
        zIndex: z,
        opacity: 0,
      ).copyWith(const SymbolOptions(iconAnchor: 'center'));
      _players[p.seat] = _PlayerSymbols(
        pin: p,
        at: at,
        head: await c.addSymbol(
          hidden(
            _pinImageName(p, pointer: true),
            p.isMe ? MapLayering.myPinZ : MapLayering.playerPinZ,
          ),
        ),
        label: await c.addSymbol(hidden(whole.name, MapLayering.captionZ)),
        whole: whole,
        short: short,
      );
    }
  }

  /// The camera that shows everybody, at once: the round's result does not
  /// move (A13.6).
  Future<void> _fitPlayers(MapLibreMapController c, GuessMapOverlay o) async {
    final size = (context.findRenderObject() as RenderBox?)?.size;
    if (size == null || size.isEmpty) return;
    _playersFittedFor = size;
    final camera = fitPlayerCamera(
      map: size,
      correct: o.correct,
      guesses: o.players.map((p) => p.point),
      padding: widget.config.fitPadding ?? const EdgeInsets.all(_fitPadding),
      style: widget.config.playerStyle,
      reserved: widget.config.captionReserve,
      maxZoom: _source == MapSource.pmtiles ? 7 : null,
    );
    await c.moveCamera(
      CameraUpdate.newLatLngZoom(_latLng(camera.center), camera.zoom),
    );
  }

  /// Avatars and labels where [placePlayerPins] puts them; again whenever
  /// the camera stops.
  Future<void> _layoutPlayers() async {
    final c = _map;
    final o = widget.config.overlay;
    if (!mounted || c == null || !_styleReady || _players.isEmpty) return;
    var size = (context.findRenderObject() as RenderBox?)?.size;
    if (size == null || size.isEmpty) return;
    if (_playersFittedFor != size) await _fitPlayers(c, o);
    if (!mounted) return;
    size = (context.findRenderObject() as RenderBox?)?.size ?? size;

    final style = widget.config.playerStyle;
    final shown = _players.values.toList();
    final answer = o.correct;
    final screen = await c.toScreenLocationBatch([
      if (answer != null) _latLng(answer),
      for (final p in shown) _latLng(p.at),
    ]);
    Offset at(int i) => Offset(screen[i].x.toDouble(), screen[i].y.toDouble());
    final first = answer == null ? 0 : 1;
    final answerLabel = _correctLabelSymbol;
    final layout = placePlayerPins(
      map: size,
      style: style,
      correctTip: answer == null ? null : at(0),
      correctLabel: _captionSizes[answerLabel?.id],
      reserved: widget.config.captionReserve?.rectsIn(size) ?? const [],
      pins: [
        for (final (i, p) in shown.indexed)
          PinToPlace(
            seat: p.pin.seat,
            tip: at(first + i),
            label: p.whole.size,
            shortLabel: p.short?.size,
            isMe: p.pin.isMe,
          ),
      ],
    );

    if (answer != null && layout.correctLabel != null) {
      await _placeCaption(
        answerLabel,
        CaptionPlacement(layout.correctLabel!, CaptionSide.centre),
        at(0),
      );
    }
    final features = <Map<String, dynamic>>[];
    Map<String, dynamic> feature(
      String kind,
      Map<String, dynamic> geometry, [
      Map<String, dynamic> more = const {},
    ]) => {
      'type': 'Feature',
      'properties': {
        'kind': kind,
        'color': colorToHex(AppColors.textPrimary),
        'width': 1,
        ...more,
      },
      'geometry': geometry,
    };
    for (final (i, p) in shown.indexed) {
      final tip = at(first + i);
      final head = layout.heads[p.pin.seat]!;
      if (head.moved) await _addPlayerImage(c, p.pin, pointer: false);
      await p.place(
        c,
        head: (
          image: _pinImageName(p.pin, pointer: !head.moved),
          offset: head.box.center - tip,
        ),
        label: switch (layout.labels[p.pin.seat]) {
          null => null,
          final l => (
            image: l.short ? p.short!.name : p.whole.name,
            offset: l.rect.center - tip,
          ),
        },
      );
      final here = [p.at.lng, p.at.lat];
      if (answer != null) {
        features.add(
          feature(
            'line',
            {
              'type': 'LineString',
              'coordinates': [
                here,
                [answer.lng, answer.lat],
              ],
            },
            {
              'color': colorToHex(
                p.pin.isMe ? AppColors.textPrimary : AppColors.track,
              ),
              'width': p.pin.isMe
                  ? AppRoomSizes.pinLineMine
                  : AppRoomSizes.pinLine,
            },
          ),
        );
      }
      if (head.moved) {
        final centre = await c.toLatLng(
          math.Point(head.box.center.dx, head.box.center.dy),
        );
        features
          ..add(
            feature('leader', {
              'type': 'LineString',
              'coordinates': [
                here,
                [unwrapLongitude(centre.longitude, p.at.lng), centre.latitude],
              ],
            }),
          )
          ..add(feature('dot', {'type': 'Point', 'coordinates': here}));
      }
    }
    // A redraw brings another idle event: only what changed is sent.
    final drawn = features.toString();
    if (drawn == _playerFeatures) return;
    _playerFeatures = drawn;
    await c.setGeoJsonSource(_playerSource, {
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  String? _playerFeatures;

  // ---- result captions (A12.2) ----------------------------------------------

  /// Logical size of each caption image, by symbol id.
  final Map<String, Size> _captionSizes = {};

  /// Offset last given to each caption symbol, by symbol id. A caption is
  /// added invisible and shown only once it has a place here (A12.3: never
  /// at its default spot over a pin or cut at the map's edge).
  final Map<String, Offset> _captionOffsets = {};

  /// A layout is scheduled even if no idle event comes (fallback).
  Timer? _captionFallback;

  /// Moves the result captions so that none covers another, a pin, a map
  /// button or the attribution ([placeResultCaptions]). Runs whenever the
  /// camera stops; a symbol is updated only when its place changes, so the
  /// update's own redraw (and the idle event after it) ends here.
  Future<void> _layoutCaptions() async {
    final c = _map;
    final reserve = widget.config.captionReserve;
    final o = widget.config.overlay;
    if (!mounted || c == null || !_styleReady) return;
    if (o.players.isNotEmpty) return _layoutPlayers();
    if (reserve == null || !o.isResult) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) return;
    final size = box.size;
    Future<Offset?> screen(GeoPoint? p) async {
      if (p == null) return null;
      final s = await c.toScreenLocation(_latLng(p));
      return Offset(s.x.toDouble(), s.y.toDouble());
    }

    final guess = await screen(o.guess);
    final correct = await screen(o.correct);
    final mid = await screen(
      o.linePath == null ? null : lineMidpoint(o.linePath!),
    );
    if (!mounted) return;
    final guessLabel = _guessLabelSymbol;
    final correctLabel = _correctLabelSymbol;
    final distance = _distanceSymbol;
    final layout = placeResultCaptions(
      map: size,
      guessPin: guess,
      guessCaption: _captionSizes[guessLabel?.id],
      correctPin: correct,
      correctCaption: _captionSizes[correctLabel?.id],
      distanceAt: mid,
      distanceCaption: _captionSizes[distance?.id],
      reserved: reserve.rectsIn(size),
    );
    await _placeCaption(guessLabel, layout.guess, guess);
    await _placeCaption(correctLabel, layout.correct, correct);
    await _placeCaption(distance, layout.distance, mid);
  }

  /// Lays the captions out once the map had time to settle, in case no idle
  /// event arrives (tiles still loading, a browser that skips it).
  /// [now] = lay out at once too (no camera move pending: the camera fit's
  /// own idle event does it otherwise, so captions never show mid-flight).
  void _scheduleCaptionLayout({required bool now}) {
    _captionFallback?.cancel();
    if (widget.config.captionReserve == null ||
        !widget.config.overlay.isResult) {
      return;
    }
    if (now) _enqueue(_layoutCaptions);
    _captionFallback = Timer(_captionFallbackDelay, () {
      if (mounted) _enqueue(_layoutCaptions);
    });
  }

  static const Duration _captionFallbackDelay = Duration(milliseconds: 1500);

  /// Opacity of a caption: hidden until laid out; the answer caption and
  /// the distance pill then wait for the answer pin to land (reveal 1), the
  /// guess caption is there from the start.
  double _captionOpacity(Symbol? symbol, {required bool reveals}) {
    if (symbol == null || !_captionOffsets.containsKey(symbol.id)) return 0;
    return reveals ? (_reveal >= 1 ? 1 : 0) : 1;
  }

  Future<void> _placeCaption(
    Symbol? symbol,
    CaptionPlacement? place,
    Offset? anchor,
  ) async {
    final c = _map;
    if (c == null || symbol == null || place == null || anchor == null) {
      return;
    }
    final offset = place.offsetFrom(anchor);
    final last = _captionOffsets[symbol.id];
    if (last != null && (last - offset).distance < 0.5) return;
    _captionOffsets[symbol.id] = offset;
    await c.updateSymbol(
      symbol,
      SymbolOptions(
        iconAnchor: 'center',
        iconOffset: offset,
        iconOpacity: _captionOpacity(
          symbol,
          reveals: !identical(symbol, _guessLabelSymbol),
        ),
      ),
    );
  }

  Future<void> _fit(MapBounds b, {required bool animate}) async {
    if (animate) _cameraStarted();
    final size = (context.findRenderObject() as RenderBox?)?.size;
    final wanted =
        widget.config.fitPadding ?? const EdgeInsets.all(_fitPadding);
    final pad = size == null
        ? wanted
        : GuessMapConfig.clampFitPadding(wanted, size);
    final update = CameraUpdate.newLatLngBounds(
      _bounds(b),
      left: pad.left,
      top: pad.top,
      right: pad.right,
      bottom: pad.bottom,
    );
    if (animate) {
      await _map?.animateCamera(update);
    } else {
      await _map?.moveCamera(update);
    }
  }

  /// Result camera (A12.3): like [_fit], but the zoom may go below 0 and the
  /// top keeps the pin head when the map is short (`fitResultCamera`).
  Future<void> _fitResult(MapBounds b, List<GeoPoint> pins) async {
    final size = (context.findRenderObject() as RenderBox?)?.size;
    if (size == null || size.isEmpty) {
      await _fit(b, animate: true);
      return;
    }
    _cameraStarted();
    final camera = fitResultCamera(
      map: size,
      bounds: b,
      padding: widget.config.fitPadding ?? const EdgeInsets.all(_fitPadding),
      // Pins stay clear of the enlarge and +/− buttons.
      pins: pins,
      reserved: widget.config.captionReserve,
      maxZoom: _source == MapSource.pmtiles ? 7 : resultMaxZoom,
    );
    // A fixed length: the camera stops before the answer pin falls
    // (AppMotion.resultRevealAt).
    await _map?.animateCamera(
      CameraUpdate.newLatLngZoom(_latLng(camera.center), camera.zoom),
      duration: _resultFitDuration,
    );
  }

  static const Duration _resultFitDuration = Duration(milliseconds: 1000);

  @override
  void resetCamera() {
    if (!_styleReady) return; // the style-loaded step opens on the region
    _enqueue(() => _moveToInitial(animate: false, forceWorld: true));
  }

  Future<void> _moveToInitial({
    required bool animate,
    bool forceWorld = false,
  }) async {
    final b = widget.config.initialBounds;
    final world = widget.config.worldCamera;
    _opening.left();
    if (b != null) {
      await _fit(b, animate: animate);
    } else if (world != null) {
      final size = (context.findRenderObject() as RenderBox?)?.size;
      final camera = world(size ?? Size.zero);
      final update = CameraUpdate.newLatLngZoom(
        _latLng(camera.center),
        camera.zoom,
      );
      await (animate ? _map?.animateCamera(update) : _map?.moveCamera(update));
      _opening.opened(_cameraNow);
    } else if (!animate && !forceWorld) {
      return; // world view comes from initialCameraPosition
    } else if (!animate) {
      await _map?.moveCamera(
        CameraUpdate.newLatLngZoom(const LatLng(20, 0), 1.5),
      );
    } else {
      await _map?.animateCamera(
        CameraUpdate.newLatLngZoom(const LatLng(20, 0), 1.5),
      );
    }
  }

  // ---- overlay (pin, correct point, line, ring) ----------------------------

  /// A pin symbol. maplibre_gl's symbol layer reads every text/sort property
  /// from the feature (`['get', ...]`) and a missing one is `null`, which
  /// MapLibre GL JS logs as "Expected value to be of type string, but found
  /// null". The pins have no text, so these are neutral valid values (the
  /// look does not change).
  SymbolOptions _pinSymbol(
    LatLng at,
    String image, {
    int zIndex = MapLayering.pinZ,
    double opacity = 1,
  }) => SymbolOptions(
    geometry: at,
    iconImage: image,
    iconAnchor: 'bottom',
    iconOpacity: opacity,
    iconSize: 1,
    iconRotate: 0,
    iconOffset: const Offset(0, 0),
    textMaxWidth: 10,
    textRotate: 0,
    textTransform: 'none',
    textSize: 16,
    textLetterSpacing: 0,
    textJustify: 'center',
    textAnchor: 'center',
    textOffset: const Offset(0, 0),
    zIndex: zIndex,
  );

  GuessMapOverlay? _shown;
  bool _cameraDoneForOverlay = false;

  static const Map<String, dynamic> _emptyCollection = {
    'type': 'FeatureCollection',
    'features': <dynamic>[],
  };

  Future<void> _syncOverlay() async {
    final c = _map;
    if (c == null || !_styleReady) return;
    final o = widget.config.overlay;
    final previous = _shown;

    if (previous == null ||
        previous.guess != o.guess ||
        previous.isResult != o.isResult) {
      if (_guessSymbol != null) {
        await c.removeSymbol(_guessSymbol!);
        _guessSymbol = null;
      }
      // A pin the player just dropped falls in (A12.3); a pin that was
      // already there (map rebuilt, result view) does not.
      final falls =
          o.guess != null &&
          !o.isResult &&
          previous != null &&
          !previous.isResult &&
          mounted &&
          !AppMotion.reduce(context);
      _cancelDrop(show: false);
      if (o.guess != null) {
        _guessSymbol = await c.addSymbol(
          _pinSymbol(
            _latLng(o.guess!),
            o.isResult ? 'pin-guess-result' : 'pin-guess',
            opacity: falls ? 0 : 1,
          ),
        );
        if (falls) await _startDrop(_guessSymbol!, o.guess!, PinKind.guess);
      }
    }

    if (previous == null || previous.correct != o.correct) {
      if (_correctSymbol != null) {
        await c.removeSymbol(_correctSymbol!);
        _correctSymbol = null;
      }
      if (o.correct != null) {
        _correctDropped = false;
        _correctSymbol = await c.addSymbol(
          _pinSymbol(
            _latLng(o.correct!),
            'pin-correct',
            opacity: _reveal >= 1 ? 1 : 0,
          ).copyWith(
            // The room's pin of the right place is larger (A13.6).
            SymbolOptions(
              iconSize: o.players.isEmpty
                  ? 1
                  : widget.config.playerStyle.correct.width / resultPinWidth,
            ),
          ),
        );
        if (_reveal >= 1) _correctDropped = true;
      }
    }

    final pathChanged =
        previous == null ||
        previous.linePath?.length != o.linePath?.length ||
        (o.linePath != null &&
            (previous.linePath!.first != o.linePath!.first ||
                previous.linePath!.last != o.linePath!.last));
    if (pathChanged) await _applyProgress();

    // Captions (pins and distance pill): images drawn on demand.
    if (previous == null || previous.guessLabel != o.guessLabel) {
      _guessLabelSymbol = await _replaceCaption(
        _guessLabelSymbol,
        o.guessLabel,
        o.guess,
        offsetUp: _pinHeight + _captionGap,
      );
    }
    if (previous == null || previous.correctLabel != o.correctLabel) {
      _correctLabelSymbol = await _replaceCaption(
        _correctLabelSymbol,
        o.correctLabel,
        o.correct,
        offsetUp: _pinHeight + _captionGap,
        textColor: AppColors.onMarker,
        fillColor: AppColors.marker,
        borderColor: AppColors.onMarker,
        fontSize: o.players.isEmpty
            ? null
            : widget.config.playerStyle.correctLabelSize,
      );
    }
    final playersChanged = !listEquals(
      previous?.players ?? const [],
      o.players,
    );
    if (playersChanged) {
      _playerFeatures = null;
      await _syncPlayers(c, o);
    }
    final midpoint = o.linePath == null ? null : lineMidpoint(o.linePath!);
    if (previous == null ||
        previous.distanceLabel != o.distanceLabel ||
        previous.linePath?.length != o.linePath?.length) {
      _distanceSymbol = await _replaceCaption(
        _distanceSymbol,
        o.distanceLabel,
        midpoint,
        offsetUp: 0,
        anchor: 'center',
        zIndex: MapLayering.distancePillZ,
        textColor: AppColors.onAccent,
        fillColor: AppColors.accent,
        borderColor: AppColors.onAccent,
      );
    }
    final captionsChanged =
        previous == null ||
        previous.guessLabel != o.guessLabel ||
        previous.correctLabel != o.correctLabel ||
        previous.distanceLabel != o.distanceLabel ||
        previous.isResult != o.isResult;
    if (captionsChanged) _captionsRevealed = null;
    await _applyReveal();

    if (previous == null || previous.acceptanceRing != o.acceptanceRing) {
      await c.setGeoJsonSource(_ringSource, _ringGeoJson(o.acceptanceRing));
    }

    _shown = o;

    // Result view: fit everything once per result.
    var fitStarted = false;
    if (o.players.isNotEmpty) {
      if (playersChanged) {
        _cameraDoneForOverlay = true;
        // The map went from its card to the whole area in the frame that
        // brought these pins: its canvas follows a moment later.
        await SchedulerBinding.instance.endOfFrame;
        if (!mounted) return;
        await _fitPlayers(c, o);
        await _layoutPlayers();
        _scheduleCaptionLayout(now: false);
      }
    } else if (o.isResult) {
      if (!_cameraDoneForOverlay) {
        _cameraDoneForOverlay = true;
        fitStarted = o.fitBounds != null || o.focusPoint != null;
        if (o.fitBounds != null) {
          final path = o.linePath;
          await _fitResult(o.fitBounds!, [
            if (path != null && path.isNotEmpty) ...[
              path.first,
              path.last,
            ] else ...[
              ?o.guess,
              ?o.correct,
            ],
          ]);
        } else if (o.focusPoint != null) {
          _cameraStarted();
          await c.animateCamera(
            CameraUpdate.newLatLngZoom(_latLng(o.focusPoint!), 6),
          );
        }
      }
    } else {
      _cameraDoneForOverlay = false;
    }
    if (captionsChanged && o.isResult && o.players.isEmpty) {
      _scheduleCaptionLayout(now: !fitStarted);
    }
  }

  static const double _pinHeight = 40;
  static const double _captionGap = 6;

  /// Replaces a caption symbol: removes [old], draws [text] to an image and
  /// adds a symbol at [at]. Null text or point = no symbol.
  Future<Symbol?> _replaceCaption(
    Symbol? old,
    String? text,
    GeoPoint? at, {
    required double offsetUp,
    String anchor = 'bottom',
    Color textColor = AppColors.textPrimary,
    Color fillColor = AppColors.surface,
    Color borderColor = AppColors.borderStrong,
    int zIndex = MapLayering.captionZ,
    double? fontSize,
  }) async {
    final c = _map;
    if (c == null) return null;
    if (old != null) {
      _captionSizes.remove(old.id);
      _captionOffsets.remove(old.id);
      await c.removeSymbol(old);
    }
    if (text == null || text.isEmpty || at == null) return null;
    final pill = await buildPillPng(
      text,
      textColor: textColor,
      fillColor: fillColor,
      borderColor: borderColor,
      fontSize: fontSize ?? 13,
    );
    final name = 'caption-${_imageCounter++}';
    await c.addImage(name, pill.bytes, false, 2);
    final symbol = await c.addSymbol(
      _pinSymbol(_latLng(at), name, zIndex: zIndex).copyWith(
        SymbolOptions(
          iconAnchor: anchor,
          iconOffset: Offset(0, -offsetUp),
          // Hidden until _layoutCaptions has placed it.
          iconOpacity: widget.config.captionReserve == null ? 1 : 0,
        ),
      ),
    );
    _captionSizes[symbol.id] = pill.size;
    return symbol;
  }

  /// Draws the part of the line given by [_lineProgress].
  Future<void> _applyProgress() async {
    _progressQueued = false;
    final c = _map;
    if (c == null || !_styleReady) return;
    final path = widget.config.overlay.linePath;
    if (path == null) {
      await c.setGeoJsonSource(_lineSource, _emptyCollection);
      return;
    }
    final part = partialLine(path, _lineProgress);
    await c.setGeoJsonSource(_lineSource, {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final p in part) [p.lng, p.lat],
            ],
          },
        },
      ],
    });
  }

  /// Answer pin (A12.3): hidden while [_reveal] is 0, falls in (drawn by
  /// Flutter, [FallingPin]) when the reveal starts, shown for good at 1. Its
  /// caption and the distance pill appear at the end. A few symbol updates
  /// per result, none per frame.
  Future<void> _applyReveal() async {
    final c = _map;
    if (c == null || !_styleReady) return;
    final correct = _correctSymbol;
    final t = _reveal.clamp(0.0, 1.0);
    if (correct != null) {
      if (t <= 0) {
        if (_correctDropped || _dropping?.symbol == correct) {
          _cancelDrop(show: false);
          _correctDropped = false;
          await c.updateSymbol(correct, const SymbolOptions(iconOpacity: 0));
        }
      } else if (!_correctDropped && _dropping?.symbol != correct) {
        _correctDropped = true;
        if (t >= 1 || !mounted || AppMotion.reduce(context)) {
          await c.updateSymbol(correct, const SymbolOptions(iconOpacity: 1));
        } else {
          await _startDrop(
            correct,
            widget.config.overlay.correct!,
            PinKind.correct,
          );
        }
      } else if (t >= 1 && _dropping?.symbol == correct) {
        // Skipped to the end: the pin lands at once.
        _cancelDrop(show: true);
      }
    }
    final shown = t >= 1 ? 1.0 : 0.0;
    if (shown == _captionsRevealed) return;
    _captionsRevealed = shown;
    final laidOut = widget.config.captionReserve != null;
    for (final s in [_correctLabelSymbol, _distanceSymbol]) {
      if (s == null) continue;
      await c.updateSymbol(
        s,
        SymbolOptions(
          iconOpacity: laidOut ? _captionOpacity(s, reveals: true) : shown,
        ),
      );
    }
  }

  /// Last opacity given to the answer caption / distance pill by
  /// [_applyReveal] (null = not yet).
  double? _captionsRevealed;

  // ---- falling pin (A12.3) -------------------------------------------------

  final Map<PinKind, Uint8List> _pinPngs = {};
  late final AnimationController _drop = AnimationController(
    vsync: this,
    duration: AppMotion.pinDrop,
  );
  ({Symbol symbol, Offset point, PinKind kind})? _dropping;

  /// The answer pin has fallen (or is falling) for the current result.
  bool _correctDropped = false;

  /// [symbol] is hidden; a Flutter pin falls onto its screen point, then the
  /// symbol shows. A camera move during the fall ends it at once.
  Future<void> _startDrop(Symbol symbol, GeoPoint at, PinKind kind) async {
    final c = _map;
    final png = _pinPngs[kind];
    if (c == null || png == null || !mounted || c.isCameraMoving) {
      await c?.updateSymbol(symbol, const SymbolOptions(iconOpacity: 1));
      return;
    }
    final s = await c.toScreenLocation(_latLng(at));
    if (!mounted) return;
    setState(() {
      _dropping = (
        symbol: symbol,
        point: Offset(s.x.toDouble(), s.y.toDouble()),
        kind: kind,
      );
    });
    _drop.forward(from: 0).whenCompleteOrCancel(() {
      if (_dropping?.symbol == symbol && _drop.isCompleted) {
        _cancelDrop(show: true);
      }
    });
  }

  /// Ends a fall; [show] = the real symbol appears (else it stays hidden).
  void _cancelDrop({required bool show}) {
    final d = _dropping;
    if (d == null) return;
    _drop.stop();
    final c = _map;
    if (show && c != null) {
      // The Flutter pin goes once the symbol is drawn (no blink).
      _enqueue(() async {
        try {
          await c.updateSymbol(d.symbol, const SymbolOptions(iconOpacity: 1));
        } on Object {
          // The symbol went meanwhile (a new pin): nothing to show.
        }
        if (mounted && identical(_dropping, d)) {
          setState(() => _dropping = null);
        }
      });
    } else if (mounted) {
      setState(() => _dropping = null);
    }
  }

  void _onCameraChanged() {
    final c = _map;
    if (c != null &&
        c.isCameraMoving &&
        _dropping != null &&
        _drop.isAnimating) {
      _cancelDrop(show: true);
    }
  }

  Map<String, dynamic> _ringGeoJson(List<GeoPoint>? ring) {
    if (ring == null) return _emptyCollection;
    return {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {
            'type': 'Polygon',
            'coordinates': [
              [
                for (final p in ring) [p.lng, p.lat],
              ],
            ],
          },
        },
      ],
    };
  }

  // ---- GuessMapDelegate ----------------------------------------------------

  @override
  void setResultProgress({required double line, required double reveal}) {
    _lineProgress = line;
    _reveal = reveal;
    if (_progressQueued) return;
    _progressQueued = true;
    _enqueue(() async {
      await _applyProgress();
      await _applyReveal();
    });
  }

  @override
  void zoomIn() => unawaited(_map?.animateCamera(CameraUpdate.zoomIn()));

  @override
  void zoomOut() => unawaited(_map?.animateCamera(CameraUpdate.zoomOut()));

  @override
  void panBy(double dx, double dy) =>
      unawaited(_map?.animateCamera(CameraUpdate.scrollBy(dx, dy)));

  @override
  GeoPoint? center() {
    final t = _map?.cameraPosition?.target;
    return t == null ? null : GeoPoint(t.latitude, t.longitude);
  }

  @override
  Future<List<PlaceCandidate>> placesNear(GeoPoint point) async {
    final c = _map;
    if (c == null || !_styleReady || _placeLayerIds.isEmpty) return const [];
    final waiter = _idleWaiter;
    if (waiter != null && !waiter.isCompleted) {
      await waiter.future.timeout(const Duration(seconds: 3), onTimeout: () {});
    }
    if (!mounted) return const [];
    final screen = await c.toScreenLocation(_latLng(point));
    final rect = Rect.fromCenter(
      center: Offset(screen.x.toDouble(), screen.y.toDouble()),
      width: _queryBox,
      height: _queryBox,
    );
    final features = await c.queryRenderedFeaturesInRect(
      rect,
      _placeLayerIds,
      null,
    );
    final result = <PlaceCandidate>[];
    for (final f in features) {
      if (f is! Map) continue;
      final geometry = f['geometry'];
      final props = f['properties'];
      if (geometry is! Map || props is! Map) continue;
      if (geometry['type'] != 'Point') continue;
      final coords = geometry['coordinates'];
      if (coords is! List || coords.length < 2) continue;
      String? str(String key) {
        final v = props[key];
        return v is String && v.isNotEmpty ? v : null;
      }

      result.add(
        PlaceCandidate(
          point: GeoPoint(
            (coords[1] as num).toDouble(),
            (coords[0] as num).toDouble(),
          ),
          placeClass: placeClassFromTag(str('class') ?? str('kind')),
          name: str('name'),
          localizedNames: {
            for (final lang in const ['tr', 'en'])
              if (str('name:$lang') != null) lang: str('name:$lang')!,
          },
        ),
      );
    }
    return result;
  }

  // ---- build ---------------------------------------------------------------

  void _onMapClick(math.Point<double> point, LatLng latLng) {
    // No pin on a map that is not drawn yet (A12.3).
    if (!widget.config.tapEnabled || !_styleReady) return;
    widget.config.onTap(GeoPoint(latLng.latitude, latLng.longitude));
  }

  /// Full attribution at every size (A12.2: no short form); it wraps to a
  /// second line on a narrow map instead of being cut.
  String _attribution() => _source == MapSource.openfreemap
      ? 'OpenFreeMap © OpenMapTiles Data from OpenStreetMap'
      : '© OpenStreetMap contributors · Protomaps';

  void _onMapCreated(MapLibreMapController c) {
    _map = c;
    c.addListener(_onCameraChanged);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _onLayout(box.biggest);
      return _buildMap(context, box.biggest);
    },
  );

  /// How far out the map goes: a result as far as its pins need; a game
  /// without a region as far as its opening view; else one world (zoom 0).
  double _minZoom(Size size) {
    final c = widget.config;
    if (c.overlay.isResult) return resultMinZoom;
    final world = c.initialBounds == null ? c.worldCamera : null;
    return world == null ? 0 : math.min(0, world(size).zoom);
  }

  Widget _buildMap(BuildContext context, Size size) {
    return FutureBuilder<String>(
      future: _style,
      builder: (context, snap) {
        if (snap.hasError || _error != null) {
          return _Message('${snap.error ?? _error}');
        }
        if (!snap.hasData) {
          return const ColoredBox(color: AppColors.mapSea);
        }
        // Only the first frame: the exact zoom follows once the style is in
        // (_moveToInitial), under the loading cover.
        final opening = widget.config.worldCamera?.call(size);
        return Stack(
          fit: StackFit.expand,
          children: [
            MapLibreMap(
              styleString: snap.data!,
              initialCameraPosition: opening == null
                  ? const CameraPosition(target: LatLng(20, 0), zoom: 1.5)
                  : CameraPosition(
                      target: _latLng(opening.center),
                      zoom: opening.zoom,
                    ),
              minMaxZoomPreference: MinMaxZoomPreference(
                _minZoom(size),
                _source == MapSource.pmtiles ? 7 : 19,
              ),
              compassEnabled: false,
              // The built-in attribution control is off: our own always-visible
              // label below is the only one (maplibre_gl: attributionEnabled).
              attributionEnabled: false,
              trackCameraPosition: true,
              onMapCreated: _onMapCreated,
              onMapIdle: _onMapIdle,
              onStyleLoadedCallback: _onStyleLoaded,
              onMapClick: _onMapClick,
            ),
            if (_dropping case final d?)
              if (_pinPngs[d.kind] case final png?)
                FallingPin(point: d.point, image: png, progress: _drop),
            // Always-visible attribution (required by OpenFreeMap / ODbL), in
            // the only attribution shown (the map's own control is off).
            Positioned(
              left: AppSpacing.s8,
              right: AppSpacing.s8 + widget.config.attributionRightInset,
              top: widget.config.attributionTop ? AppSpacing.s4 : null,
              bottom: widget.config.attributionTop ? null : AppSpacing.s4,
              child: IgnorePointer(
                child: Align(
                  alignment: widget.config.attributionEnd
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surface.withValues(
                        alpha: AppOpacity.overlay,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s4,
                      ),
                      child: Text(
                        _attribution(),
                        key: const ValueKey('map-attribution'),
                        maxLines: 2,
                        softWrap: true,
                        style: AppTextStyles.mapAttribution,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The two map symbols of a [PlayerPin] and where they were last put.
class _PlayerSymbols {
  _PlayerSymbols({
    required this.pin,
    required this.at,
    required this.head,
    required this.label,
    required this.whole,
    required this.short,
  });

  final PlayerPin pin;

  /// The guess, its longitude on the same side of the world as the answer.
  final GeoPoint at;
  final Symbol head;
  final Symbol label;
  final ({String name, Size size}) whole;
  final ({String name, Size size})? short;

  _PlacedImage? _head;
  _PlacedImage? _label;
  bool _labelShown = false;

  static bool _same(_PlacedImage? a, _PlacedImage b) =>
      a != null && a.image == b.image && (a.offset - b.offset).distance < 0.5;

  Future<void> place(
    MapLibreMapController c, {
    required _PlacedImage head,
    required _PlacedImage? label,
  }) async {
    if (!_same(_head, head)) {
      _head = head;
      await c.updateSymbol(
        this.head,
        SymbolOptions(
          iconImage: head.image,
          iconOffset: head.offset,
          iconOpacity: 1,
        ),
      );
    }
    if (label == null) {
      if (_labelShown) {
        _labelShown = false;
        await c.updateSymbol(this.label, const SymbolOptions(iconOpacity: 0));
      }
      return;
    }
    if (_labelShown && _same(_label, label)) return;
    _label = label;
    _labelShown = true;
    await c.updateSymbol(
      this.label,
      SymbolOptions(
        iconImage: label.image,
        iconOffset: label.offset,
        iconOpacity: 1,
      ),
    );
  }
}

typedef _PlacedImage = ({String image, Offset offset});

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.mapSea,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Text(
          text,
          style: AppTextStyles.caption,
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
