import '../core/widgets/year_slider_card.dart';
import 'app_localizations.dart';

extension YearSliderLabelsL10n on AppLocalizations {
  YearSliderLabels get yearSliderLabels => YearSliderLabels(
    title: yearSliderTitle,
    maxPoints: yearSliderMaxPoints,
    sliderHint: yearSliderHint,
    semanticLabel: yearSliderSemanticLabel,
    bc: eraBc,
    ad: eraAd,
    back10: yearSliderBack10,
    back1: yearSliderBack1,
    forward1: yearSliderForward1,
    forward10: yearSliderForward10,
  );
}
