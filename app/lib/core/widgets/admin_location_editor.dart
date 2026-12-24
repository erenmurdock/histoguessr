import 'package:flutter/material.dart';

import '../map/geo_point.dart';
import '../map/guess_map.dart';
import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'where_map_box.dart';

/// The place editor of the admin image form (A8.3c-2a): the shared
/// [WhereMapBox] (11:6) next to the latitude / longitude inputs, the accepted
/// radius slider with its number input and a help line. Narrower than
/// [AppSizes.adminLocationSideBySide] the map goes on top and the fields below.
///
/// The map is a platform view reached through [mapBuilder] (the game's map
/// abstraction), so widget tests plug in a fake. Everything is controlled by
/// the parent: the pin and ring come with [config], the inputs are given as
/// widgets.
class AdminLocationEditor extends StatelessWidget {
  const AdminLocationEditor({
    super.key,
    required this.config,
    required this.mapBuilder,
    required this.mapController,
    required this.mapSemanticLabel,
    required this.mapSemanticValue,
    required this.mapSemanticHint,
    required this.zoomInLabel,
    required this.zoomOutLabel,
    required this.mapLoadLabels,
    required this.mapInteractive,
    required this.onDropAtCenter,
    required this.latitudeField,
    required this.longitudeField,
    required this.radiusTitle,
    required this.radiusSemanticLabel,
    required this.radiusKm,
    required this.onRadiusChanged,
    required this.radiusField,
    required this.help,
    this.radiusSliderMax = 100,
  });

  final GuessMapConfig config;
  final GuessMapBuilder mapBuilder;
  final GuessMapController mapController;
  final String mapSemanticLabel;
  final String mapSemanticValue;
  final String mapSemanticHint;
  final String zoomInLabel;
  final String zoomOutLabel;

  /// false = read only (core fields locked): no drop-at-centre either.
  final WhereMapLoadLabels mapLoadLabels;
  final bool mapInteractive;
  final ValueChanged<GeoPoint> onDropAtCenter;

  final Widget latitudeField;
  final Widget longitudeField;

  /// "Accepted radius: 3.5 km" (already localized).
  final String radiusTitle;
  final String radiusSemanticLabel;

  /// Current radius for the slider; null (empty / invalid) parks it at 1.
  final double? radiusKm;

  /// null = read only.
  final ValueChanged<double>? onRadiusChanged;

  /// The exact value input (up to 5000 km).
  final Widget radiusField;
  final String help;
  final double radiusSliderMax;

  @override
  Widget build(BuildContext context) {
    final map = AspectRatio(
      aspectRatio: AppSizes.adminLocationMapAspect,
      child: WhereMapBox(
        config: config,
        mapBuilder: mapBuilder,
        controller: mapController,
        semanticLabel: mapSemanticLabel,
        semanticValue: mapSemanticValue,
        semanticHint: mapSemanticHint,
        zoomInLabel: zoomInLabel,
        zoomOutLabel: zoomOutLabel,
        loadLabels: mapLoadLabels,
        interactive: mapInteractive,
        onDropAtCenter: onDropAtCenter,
      ),
    );
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pair(latitudeField, longitudeField),
        const SizedBox(height: AppSpacing.s14),
        Text(radiusTitle, style: AppTextStyles.adminFieldLabel),
        _slider(),
        radiusField,
        const SizedBox(height: AppSpacing.s8),
        Text(
          help,
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textMuted,
            height: 1.5,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < AppSizes.adminLocationSideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              map,
              const SizedBox(height: AppSpacing.s14),
              fields,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 280, child: map),
            const SizedBox(width: AppSpacing.s14),
            Expanded(flex: 200, child: fields),
          ],
        );
      },
    );
  }

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: AppSpacing.s8),
      Expanded(child: b),
    ],
  );

  Widget _slider() {
    final value = (radiusKm ?? 1).clamp(1, radiusSliderMax).toDouble();
    return SizedBox(
      height: AppSizes.adminFieldHeight,
      child: Semantics(
        label: radiusSemanticLabel,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: AppSizes.adminSliderTrackHeight,
            activeTrackColor: AppColors.accentText,
            inactiveTrackColor: AppColors.border,
            disabledActiveTrackColor: AppColors.borderStrong,
            disabledInactiveTrackColor: AppColors.border,
            thumbColor: AppColors.accentText,
            disabledThumbColor: AppColors.borderStrong,
          ),
          child: Slider(
            value: value,
            min: 1,
            max: radiusSliderMax,
            divisions: (radiusSliderMax - 1).round(),
            onChanged: onRadiusChanged,
          ),
        ),
      ),
    );
  }
}
