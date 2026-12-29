import '../core/profile/nickname.dart';
import '../features/play_setup/play_setup_state.dart';
import '../features/room/game/room_titles.dart';
import '../features/room/room_state.dart';
import 'app_localizations.dart';
import 'play_setup_l10n.dart';

/// Texts of the room pages that depend on a value (A13.5).
extension RoomL10n on AppLocalizations {
  String roomTime(int seconds) => switch (seconds) {
    30 => roomTime30s,
    60 => roomTime1m,
    120 => roomTime2m,
    _ => '$seconds',
  };

  String roomKind(String? wire) => kindName(
    PlayKind.values.firstWhere(
      (k) => k.wire == wire,
      orElse: () => PlayKind.all,
    ),
  );

  /// Without a connection first; a guest is named as one, the check mark
  /// tells that they are ready.
  String roomStatus(RoomPlayer p) => !p.connected
      ? roomStatusOffline
      : p.isOwner
      ? roomStatusOwner
      : p.isGuest
      ? roomStatusGuest
      : p.ready
      ? roomStatusReady
      : roomStatusWaiting;

  String roomTitle(RoomTitle title) => switch (title) {
    RoomTitle.timeTraveler => roomTitleTimeTraveler,
    RoomTitle.compass => roomTitleCompass,
    RoomTitle.sharpshooter => roomTitleSharpshooter,
    RoomTitle.lightning => roomTitleLightning,
    RoomTitle.comeback => roomTitleComeback,
    RoomTitle.steady => roomTitleSteady,
  };

  String roomTitleWhy(RoomTitle title) => switch (title) {
    RoomTitle.timeTraveler => roomTitleTimeTravelerWhy,
    RoomTitle.compass => roomTitleCompassWhy,
    RoomTitle.sharpshooter => roomTitleSharpshooterWhy,
    RoomTitle.lightning => roomTitleLightningWhy,
    RoomTitle.comeback => roomTitleComebackWhy,
    RoomTitle.steady => roomTitleSteadyWhy,
  };

  String roomNameProblem(NicknameProblem problem) => switch (problem) {
    NicknameProblem.tooShort => identityNameTooShort,
    NicknameProblem.tooLong => identityNameTooLong,
    NicknameProblem.badCharacter => identityNameBadCharacter,
    NicknameProblem.noLetter => identityNameNoLetter,
  };
}
