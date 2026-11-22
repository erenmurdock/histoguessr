import '../core/widgets/legal_links.dart';
import 'app_localizations.dart';

extension LegalLabelsL10n on AppLocalizations {
  /// [withKvkkLead]: the KVKK notice stands on its own line (sign-in screen).
  LegalLabels legalLabels({bool withKvkkLead = false}) => LegalLabels(
    terms: legalTerms,
    privacy: legalPrivacy,
    kvkk: legalKvkk,
    newTab: legalOpensInNewTab,
    kvkkLead: withKvkkLead ? legalKvkkLead : null,
  );
}
