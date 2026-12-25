import '../core/widgets/legal_links.dart';
import 'app_localizations.dart';

extension LegalLabelsL10n on AppLocalizations {
  /// [short]: "Koşullar · Gizlilik · KVKK" on one line (profile, A12.4b).
  /// [withKvkkLead]: the KVKK notice stands on its own line (sign-in screen).
  LegalLabels legalLabels({bool withKvkkLead = false, bool short = false}) =>
      LegalLabels(
        terms: legalTerms,
        privacy: legalPrivacy,
        kvkk: legalKvkk,
        newTab: legalOpensInNewTab,
        shortNames: short
            ? (legalTermsShort, legalPrivacyShort, legalKvkkShort)
            : null,
        kvkkLead: withKvkkLead ? legalKvkkLead : null,
      );
}
