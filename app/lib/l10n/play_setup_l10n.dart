import '../features/play_setup/play_setup_state.dart';
import 'app_localizations.dart';

/// Names of eras, regions and setup choices. The lookup tables hold only ids
/// (A2.1), so every label comes from the language files; an id the app does
/// not know yet shows as the id itself.
extension PlaySetupL10n on AppLocalizations {
  String eraName(String id) => switch (id) {
    'ancient' => eraAncient,
    'medieval' => eraMedieval,
    'early_modern' => eraEarlyModern,
    'nineteenth_century' => eraNineteenthCentury,
    'early_twentieth' => eraEarlyTwentieth,
    'modern' => eraModern,
    _ => id,
  };

  /// Year span shown beside the era name; null when the name is the span.
  String? eraRange(String id) => switch (id) {
    'ancient' => eraAncientRange,
    'medieval' => eraMedievalRange,
    'early_modern' => eraEarlyModernRange,
    'nineteenth_century' => eraNineteenthCenturyRange,
    _ => null,
  };

  String regionName(String? id) => switch (id) {
    null => playRegionWorld,
    'turkey' => regionTurkey,
    'europe' => regionEurope,
    'middle_east' => regionMiddleEast,
    'asia' => regionAsia,
    'africa' => regionAfrica,
    'americas' => regionAmericas,
    'oceania' => regionOceania,
    _ => id,
  };

  String kindName(PlayKind kind) => switch (kind) {
    PlayKind.all => playKindAll,
    PlayKind.real => playKindReal,
    PlayKind.ai => playKindAi,
  };

  String timeName(PlayTime time) => switch (time) {
    PlayTime.none => playTimeNone,
    PlayTime.twoMinutes => playTime2m,
    PlayTime.oneMinute => playTime1m,
    PlayTime.thirtySeconds => playTime30s,
  };

  /// "Antik, Orta Çağ" or "Tüm dönemler".
  String eraSummary(List<String> eraIds) =>
      eraIds.isEmpty ? playEraAll : eraIds.map(eraName).join(', ');
}
