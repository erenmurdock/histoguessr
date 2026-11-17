// Developer-only page for the "Where?" card (A5.2b). Exempt from the l10n rule
// (lib/dev) for its own controls; the card itself uses l10n. Never shown in
// production. Open with
// `--dart-define=DEV_PAGE=map --dart-define=MAP_STYLE_URL=<OpenFreeMap style>`
// (default path) or, as the fallback,
// `--dart-define=MAP_SOURCE=pmtiles --dart-define=MAP_PMTILES_URL=https://.../x.pmtiles`.
import 'package:flutter/material.dart';

import '../../core/map/geo_point.dart';
import '../../core/map/map_overlay.dart';
import '../../core/map/map_regions.dart';
import '../../core/map/maplibre_guess_map.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/where_card.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/where_card_labels_l10n.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key, this.onLocaleChanged});

  /// Lets the page switch the app language to check both texts.
  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  /// Sample answer for the result view (Ankara, 100 km accepted radius).
  static const _sampleResult = WhereResult(
    correct: GeoPoint(39.9334, 32.8597),
    acceptanceRadiusKm: 100,
  );

  GeoPoint? _selected;
  String? _regionId;
  bool _resultMode = false;

  Widget _toggle(String label, bool active, VoidCallback onTap) => AppButton(
    label: label,
    size: AppButtonSize.small,
    variant: active ? AppButtonVariant.primary : AppButtonVariant.tonal,
    onPressed: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final selected = _selected;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WhereCard(
                  selected: selected,
                  onChanged: (p) => setState(() => _selected = p),
                  regionId: _regionId,
                  result: _resultMode ? _sampleResult : null,
                  labels: l.whereLabels,
                  languageCode: lang,
                  mapBuilder: MapLibreGuessMap.builder,
                ),
                const SizedBox(height: AppSpacing.s24),
                Text('DEV  region', style: AppTextStyles.caption),
                const SizedBox(height: AppSpacing.s8),
                Wrap(
                  spacing: AppSpacing.s8,
                  runSpacing: AppSpacing.s8,
                  children: [
                    _toggle(
                      'World',
                      _regionId == null,
                      () => setState(() => _regionId = null),
                    ),
                    for (final id in regionBounds.keys)
                      _toggle(
                        id,
                        _regionId == id,
                        () => setState(() => _regionId = id),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s16),
                Text('DEV  mode / language', style: AppTextStyles.caption),
                const SizedBox(height: AppSpacing.s8),
                Wrap(
                  spacing: AppSpacing.s8,
                  runSpacing: AppSpacing.s8,
                  children: [
                    _toggle(
                      'Guess',
                      !_resultMode,
                      () => setState(() => _resultMode = false),
                    ),
                    _toggle(
                      'Result (Ankara, 100 km)',
                      _resultMode,
                      () => setState(() => _resultMode = true),
                    ),
                    _toggle(
                      'Clear pin',
                      false,
                      () => setState(() => _selected = null),
                    ),
                    _toggle(
                      'TR',
                      lang == 'tr',
                      () => widget.onLocaleChanged?.call(const Locale('tr')),
                    ),
                    _toggle(
                      'EN',
                      lang == 'en',
                      () => widget.onLocaleChanged?.call(const Locale('en')),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s16),
                Text(
                  'selected=${selected == null ? '-' : '${selected.lat.toStringAsFixed(5)}, ${selected.lng.toStringAsFixed(5)}'}  '
                  'region=${_regionId ?? 'world'}  '
                  'mode=${_resultMode ? 'result' : 'guess'}',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
