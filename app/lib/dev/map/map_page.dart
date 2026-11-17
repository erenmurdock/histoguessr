// Developer-only map trial page (A5.2a). Exempt from the l10n rule (lib/dev),
// never shown in production. Open with
// `--dart-define=DEV_PAGE=map --dart-define=MAP_STYLE_URL=<OpenFreeMap style>`
// (default path, MAP_SOURCE=openfreemap) or, as the fallback,
// `--dart-define=MAP_SOURCE=pmtiles --dart-define=MAP_PMTILES_URL=https://.../x.pmtiles`.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_icon_button.dart';
import 'map_config.dart';
import 'map_style.dart';
import 'pin_image.dart';
import 'pmtiles_protocol_stub.dart'
    if (dart.library.js_interop) 'pmtiles_protocol_web.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  late final Future<String> _style = _prepare();
  MapLibreMapController? _controller;
  Symbol? _pin;
  LatLng? _clicked;
  bool _styleReady = false;
  String? _error;

  final MapSource _source = resolveMapSource();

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
        // The plugin loads MapLibre GL JS itself; the style is a plain URL.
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

  Future<void> _onStyleLoaded() async {
    final c = _controller;
    if (c == null) return;
    try {
      if (_source == MapSource.openfreemap) {
        // Place-name layers: name:tr first, then name:latin, then local name.
        await c.setMapLanguage('tr');
      }
      await c.addImage('pin', await buildPinPng(), false, 2);
      _styleReady = true;
    } catch (e) {
      setState(() => _error = 'addImage failed: $e');
    }
  }

  Future<void> _onClick(math.Point<double> point, LatLng latLng) async {
    final c = _controller;
    if (c == null || !_styleReady) return;
    setState(() => _clicked = latLng);
    if (_pin != null) await c.removeSymbol(_pin!);
    _pin = await c.addSymbol(
      SymbolOptions(
        geometry: latLng,
        iconImage: 'pin',
        iconAnchor: 'bottom',
        iconSize: 1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: FutureBuilder<String>(
        future: _style,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Message('${snap.error}');
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Stack(
            children: [
              Positioned.fill(
                child: MapLibreMap(
                  styleString: snap.data!,
                  initialCameraPosition: const CameraPosition(
                    target: LatLng(20, 0),
                    zoom: 1.5,
                  ),
                  minMaxZoomPreference: _source == MapSource.pmtiles
                      ? const MinMaxZoomPreference(0, 7)
                      : const MinMaxZoomPreference(0, 19),
                  compassEnabled: false,
                  onMapCreated: (c) => _controller = c,
                  onStyleLoadedCallback: _onStyleLoaded,
                  onMapClick: _onClick,
                ),
              ),
              Positioned(
                left: AppSpacing.s16,
                top: AppSpacing.s16,
                child: PointerInterceptor(
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s12,
                      vertical: AppSpacing.s8,
                    ),
                    child: Text(
                      _error ??
                          (_clicked == null
                              ? 'Click the map'
                              : 'lat ${_clicked!.latitude.toStringAsFixed(5)}  '
                                    'lng ${_clicked!.longitude.toStringAsFixed(5)}'),
                      style: AppTextStyles.label,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: AppSpacing.s16,
                top: AppSpacing.s16,
                child: PointerInterceptor(
                  child: Column(
                    children: [
                      AppIconButton(
                        icon: LucideIcons.plus,
                        semanticLabel: 'Zoom in',
                        onPressed: () =>
                            _controller?.animateCamera(CameraUpdate.zoomIn()),
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      AppIconButton(
                        icon: LucideIcons.minus,
                        semanticLabel: 'Zoom out',
                        onPressed: () =>
                            _controller?.animateCamera(CameraUpdate.zoomOut()),
                      ),
                    ],
                  ),
                ),
              ),
              // Always-visible attribution (required by OpenFreeMap / ODbL),
              // in addition to the map's own attribution control.
              Positioned(
                left: AppSpacing.s16,
                bottom: AppSpacing.s8,
                child: Text(
                  _source == MapSource.openfreemap
                      ? 'OpenFreeMap © OpenMapTiles Data from OpenStreetMap'
                      : '© OpenStreetMap contributors · Protomaps',
                  style: AppTextStyles.tiny.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.s24),
      child: Text(text, style: AppTextStyles.body),
    ),
  );
}
