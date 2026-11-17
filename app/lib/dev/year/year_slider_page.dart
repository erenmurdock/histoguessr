// Developer-only year slider page (A5.1). Exempt from the l10n rule
// (lib/dev) for its own controls; the card itself uses l10n. Never shown in
// production. Open with `--dart-define=DEV_PAGE=year`.
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/year_slider_card.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/year_slider_labels_l10n.dart';

class YearSliderPage extends StatefulWidget {
  const YearSliderPage({super.key, this.onLocaleChanged});

  /// Lets the page switch the app language to check both texts.
  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<YearSliderPage> createState() => _YearSliderPageState();
}

class _YearSliderPageState extends State<YearSliderPage> {
  int _year = 1909;
  int _maxYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YearSliderCard(
                  year: _year,
                  maxYear: _maxYear,
                  labels: l.yearSliderLabels,
                  onChanged: (y) => setState(() => _year = y),
                ),
                const SizedBox(height: AppSpacing.s24),
                Text(
                  'DEV  year=$_year  maxYear=$_maxYear',
                  style: AppTextStyles.caption,
                ),
                Wrap(
                  spacing: AppSpacing.s8,
                  children: [
                    for (final y in [2026, 2030, 1950])
                      TextButton(
                        onPressed: () => setState(() {
                          _maxYear = y;
                          if (_year > y) _year = y;
                        }),
                        child: Text('maxYear $y'),
                      ),
                    TextButton(
                      onPressed: () =>
                          widget.onLocaleChanged?.call(const Locale('tr')),
                      child: const Text('TR'),
                    ),
                    TextButton(
                      onPressed: () =>
                          widget.onLocaleChanged?.call(const Locale('en')),
                      child: const Text('EN'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
