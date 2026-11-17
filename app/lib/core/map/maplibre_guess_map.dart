import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../theme/app_colors.dart';
import '../theme/app_opacity.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'geo_point.dart';
import 'guess_map.dart';
import 'map_config.dart';
import 'map_overlay.dart';
import 'map_style.dart';
import 'nearest_place.dart';
import 'pin_image.dart';
import 'pmtiles_protocol_stub.dart'
    if (dart.library.js_interop) 'pmtiles_protocol_web.dart';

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
  Line? _line;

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
          registerPmTilesProtocol(mapPmtilesUrl);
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
        'pin-correct',
        await buildPinPng(kind: PinKind.correct),
        false,
        2,
      );
      await c.addGeoJsonSource(_ringSource, _emptyCollection);
      await c.addFillLayer(
        _ringSource,
        _ringFill,
        FillLayerProperties(
          fillColor: colorToHex(AppColors.success),
          fillOpacity: AppOpacity.halo,
        ),
      );
      await c.addLineLayer(
        _ringSource,
        _ringLine,
        LineLayerProperties(
          lineColor: colorToHex(AppColors.success),
          lineWidth: 2,
        ),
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

  Future<void> _fit(MapBounds b, {required bool animate}) async {
    final update = CameraUpdate.newLatLngBounds(
      _bounds(b),
      left: _fitPadding,
      top: _fitPadding,
      right: _fitPadding,
      bottom: _fitPadding,
    );
    if (animate) {
      await _map?.animateCamera(update);
    } else {
      await _map?.moveCamera(update);
    }
  }

  Future<void> _moveToInitial({required bool animate}) async {
    final b = widget.config.initialBounds;
    if (b != null) {
      await _fit(b, animate: animate);
    } else if (!animate) {
      return; // world view comes from initialCameraPosition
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
  SymbolOptions _pinSymbol(LatLng at, String image) => SymbolOptions(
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
    zIndex: 0,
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

    if (previous == null || previous.guess != o.guess) {
      if (_guessSymbol != null) {
        await c.removeSymbol(_guessSymbol!);
        _guessSymbol = null;
      }
      if (o.guess != null) {
        _guessSymbol = await c.addSymbol(
          _pinSymbol(_latLng(o.guess!), 'pin-guess'),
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

    final lineChanged =
        previous == null ||
        previous.line?.length != o.line?.length ||
        (o.line != null &&
            (previous.line![0] != o.line![0] ||
                previous.line![1] != o.line![1]));
    if (lineChanged) {
      if (_line != null) {
        await c.removeLine(_line!);
        _line = null;
      }
      if (o.line != null) {
        _line = await c.addLine(
          LineOptions(
            geometry: [for (final p in o.line!) _latLng(p)],
            lineColor: colorToHex(AppColors.accent),
            lineWidth: 3,
          ),
        );
      }
    }

    if (previous == null || previous.acceptanceRing != o.acceptanceRing) {
      await c.setGeoJsonSource(_ringSource, _ringGeoJson(o.acceptanceRing));
    }

    _shown = o;

    // Result view: fit everything once per result.
    if (o.isResult) {
      if (!_cameraDoneForOverlay) {
        _cameraDoneForOverlay = true;
        if (o.fitBounds != null) {
          await _fit(o.fitBounds!, animate: true);
        } else if (o.focusPoint != null) {
          await c.animateCamera(
            CameraUpdate.newLatLngZoom(_latLng(o.focusPoint!), 6),
          );
        }
      }
    } else {
      _cameraDoneForOverlay = false;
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

  String get _attribution => _source == MapSource.openfreemap
      ? 'OpenFreeMap © OpenMapTiles Data from OpenStreetMap'
      : '© OpenStreetMap contributors · Protomaps';

  @override
  Widget build(BuildContext context) {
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
              onMapCreated: (c) => _map = c,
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
                      color: AppColors.background.withValues(
                        alpha: AppOpacity.overlay,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.r6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s4,
                      ),
                      child: Text(
                        _attribution,
                        style: AppTextStyles.tiny.copyWith(
                          color: AppColors.textSecondary,
                        ),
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
