import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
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
import 'pin_image.dart';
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

      await c.addImage('pin-guess', await buildPinPng(), false, 2);
      await c.addImage(
        'pin-guess-result',
        await buildPinPng(kind: PinKind.guessResult),
        false,
        2,
      );
      await c.addImage(
        'pin-correct',
        await buildPinPng(kind: PinKind.correct),
        false,
        2,
      );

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
    });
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
    _idleCount++;
    final w = _idleWaiter;
    if (w != null && !w.isCompleted) w.complete();
    if (widget.config.captionReserve != null &&
        widget.config.overlay.isResult) {
      _enqueue(_layoutCaptions);
    }
  }

  // TEMPORARY (A12.3 diagnosis of the result captions in a real browser):
  // debug builds only, result map only. Remove once the cause is known.
  int _idleCount = 0;
  void _diag(String message) {
    if (!kDebugMode) return;
    debugPrint('[captions] idle=$_idleCount $message');
  }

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
    if (!mounted || c == null || !_styleReady) {
      _diag('skip: not ready');
      return;
    }
    if (reserve == null || !o.isResult) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) {
      _diag('skip: no size');
      return;
    }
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
    _diag(
      'box=${size.width.toStringAsFixed(1)}x${size.height.toStringAsFixed(1)} '
      'dpr=${MediaQuery.maybeDevicePixelRatioOf(context)} '
      'guess=$guess correct=$correct mid=$mid '
      'sizes=${_captionSizes[guessLabel?.id]},'
      '${_captionSizes[correctLabel?.id]},${_captionSizes[distance?.id]} '
      'place=${layout.guess?.offsetFrom(guess ?? Offset.zero)},'
      '${layout.correct?.offsetFrom(correct ?? Offset.zero)},'
      '${layout.distance?.offsetFrom(mid ?? Offset.zero)}',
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

  /// Opacity of a caption: hidden until laid out, then [reveal] (the answer
  /// caption and the distance pill fade in with the answer pin; the guess
  /// caption is there from the start).
  double _captionOpacity(Symbol? symbol, {required bool reveals}) {
    if (symbol == null || !_captionOffsets.containsKey(symbol.id)) return 0;
    return reveals ? _reveal.clamp(0.0, 1.0) : 1;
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
    if (b != null) {
      await _fit(b, animate: animate);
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
  }) => SymbolOptions(
    geometry: at,
    iconImage: image,
    iconAnchor: 'bottom',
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
      if (o.guess != null) {
        _guessSymbol = await c.addSymbol(
          _pinSymbol(
            _latLng(o.guess!),
            o.isResult ? 'pin-guess-result' : 'pin-guess',
          ),
        );
      }
    }

    if (previous == null || previous.correct != o.correct) {
      if (_correctSymbol != null) {
        await c.removeSymbol(_correctSymbol!);
        _correctSymbol = null;
      }
      if (o.correct != null) {
        _correctSymbol = await c.addSymbol(
          _pinSymbol(_latLng(o.correct!), 'pin-correct'),
        );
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
      );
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
    await _applyReveal();

    if (previous == null || previous.acceptanceRing != o.acceptanceRing) {
      await c.setGeoJsonSource(_ringSource, _ringGeoJson(o.acceptanceRing));
    }

    _shown = o;

    // Result view: fit everything once per result.
    var fitStarted = false;
    if (o.isResult) {
      if (!_cameraDoneForOverlay) {
        _cameraDoneForOverlay = true;
        fitStarted = o.fitBounds != null || o.focusPoint != null;
        if (o.fitBounds != null) {
          await _fit(o.fitBounds!, animate: true);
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
    if (captionsChanged && o.isResult) {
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

  /// Answer pin: drops in and scales up; its caption and the distance pill
  /// fade in, all by [_reveal].
  Future<void> _applyReveal() async {
    final c = _map;
    if (c == null || !_styleReady) return;
    final t = _reveal.clamp(0.0, 1.0);
    final correct = _correctSymbol;
    if (correct != null) {
      await c.updateSymbol(
        correct,
        SymbolOptions(
          iconOpacity: t,
          iconSize: 0.6 + 0.4 * t,
          iconOffset: Offset(0, -_dropHeight * (1 - t)),
        ),
      );
    }
    final laidOut = widget.config.captionReserve != null;
    for (final s in [_correctLabelSymbol, _distanceSymbol]) {
      if (s == null) continue;
      await c.updateSymbol(
        s,
        SymbolOptions(
          iconOpacity: laidOut ? _captionOpacity(s, reveals: true) : t,
        ),
      );
    }
  }

  static const double _dropHeight = 24;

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
    if (!widget.config.tapEnabled) return;
    widget.config.onTap(GeoPoint(latLng.latitude, latLng.longitude));
  }

  /// Full attribution at every size (A12.2: no short form); it wraps to a
  /// second line on a narrow map instead of being cut.
  String _attribution() => _source == MapSource.openfreemap
      ? 'OpenFreeMap © OpenMapTiles Data from OpenStreetMap'
      : '© OpenStreetMap contributors · Protomaps';

  void _onMapCreated(MapLibreMapController c) {
    _map = c;
  }

  @override
  Widget build(BuildContext context) => _buildMap(context);

  Widget _buildMap(BuildContext context) {
    return FutureBuilder<String>(
      future: _style,
      builder: (context, snap) {
        if (snap.hasError || _error != null) {
          return _Message('${snap.error ?? _error}');
        }
        if (!snap.hasData) {
          return const ColoredBox(color: AppColors.mapSea);
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            MapLibreMap(
              styleString: snap.data!,
              initialCameraPosition: const CameraPosition(
                target: LatLng(20, 0),
                zoom: 1.5,
              ),
              minMaxZoomPreference: _source == MapSource.pmtiles
                  ? const MinMaxZoomPreference(0, 7)
                  : const MinMaxZoomPreference(0, 19),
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
            // Always-visible attribution (required by OpenFreeMap / ODbL), in
            // the only attribution shown (the map's own control is off).
            Positioned(
              left: AppSpacing.s8,
              right: AppSpacing.s8,
              bottom: AppSpacing.s4,
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.centerLeft,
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
