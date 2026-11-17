import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/painting.dart';

import '../theme/app_colors.dart';
import 'map_config.dart';

/// `#rrggbb` for a theme color (map styles take CSS colors).
String colorToHex(Color c) {
  String two(double v) => (v * 255).round().toRadixString(16).padLeft(2, '0');
  return '#${two(c.r)}${two(c.g)}${two(c.b)}';
}

/// Fallback path (MAP_SOURCE=pmtiles): loads the style template (assets/map/style.json) and fills the colors from
/// the theme and the archive URL, so no color code is repeated in the JSON.
Future<String> loadMapStyle({String? pmtilesUrl}) async {
  final template = await rootBundle.loadString('assets/map/style.json');
  return template
      .replaceAll('{{PMTILES_URL}}', pmtilesUrl ?? mapPmtilesUrl)
      .replaceAll('{{SEA}}', colorToHex(AppColors.mapSea))
      .replaceAll('{{LAND}}', colorToHex(AppColors.mapLand))
      .replaceAll('{{STROKE}}', colorToHex(AppColors.mapLandStroke))
      .replaceAll('{{TEXT_PRIMARY}}', colorToHex(AppColors.textPrimary))
      .replaceAll('{{TEXT_SECONDARY}}', colorToHex(AppColors.textSecondary))
      .replaceAll('{{HALO}}', colorToHex(AppColors.background));
}
