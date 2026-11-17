// Developer-only (A5.2a map trial), exempt from the l10n rule.
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/painting.dart';

import '../../core/theme/app_colors.dart';
import 'map_config.dart';

String _hex(Color c) {
  String two(double v) => (v * 255).round().toRadixString(16).padLeft(2, '0');
  return '#${two(c.r)}${two(c.g)}${two(c.b)}';
}

/// Fallback path (MAP_SOURCE=pmtiles): loads the style template (assets/map/style.json) and fills the colors from
/// the theme and the archive URL, so no color code is repeated in the JSON.
Future<String> loadMapStyle({String? pmtilesUrl}) async {
  final template = await rootBundle.loadString('assets/map/style.json');
  return template
      .replaceAll('{{PMTILES_URL}}', pmtilesUrl ?? mapPmtilesUrl)
      .replaceAll('{{SEA}}', _hex(AppColors.mapSea))
      .replaceAll('{{LAND}}', _hex(AppColors.mapLand))
      .replaceAll('{{STROKE}}', _hex(AppColors.mapLandStroke))
      .replaceAll('{{TEXT_PRIMARY}}', _hex(AppColors.textPrimary))
      .replaceAll('{{TEXT_SECONDARY}}', _hex(AppColors.textSecondary))
      .replaceAll('{{HALO}}', _hex(AppColors.background));
}
