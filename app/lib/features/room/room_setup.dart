import '../../core/api/models/room_models.dart';
import '../play_setup/play_setup_state.dart';

/// Round times a room can have (a room always has a limit).
const List<int> roomRoundTimes = [30, 60, 120];

/// The settings of a room while they are being chosen: era, region and photo
/// type work as in Free Play ([PlaySetup]), the time is the room's own.
class RoomSetup {
  const RoomSetup({this.play = PlaySetup.defaults, this.seconds = 60});

  factory RoomSetup.of(RoomSettings settings) {
    final f = settings.filters;
    return RoomSetup(
      play: PlaySetup(
        eraIds: f.eraIds ?? const [],
        regionId: f.regionId,
        kind: PlayKind.values.firstWhere(
          (k) => k.wire == f.kind,
          orElse: () => PlayKind.all,
        ),
      ),
      seconds: settings.roundTimeLimitSeconds,
    );
  }

  final PlaySetup play;
  final int seconds;

  RoomSettings toSettings() =>
      RoomSettings(filters: play.toFilters(), roundTimeLimitSeconds: seconds);

  RoomSetup withPlay(PlaySetup play) => RoomSetup(play: play, seconds: seconds);

  RoomSetup withSeconds(int seconds) => RoomSetup(play: play, seconds: seconds);

  @override
  bool operator ==(Object other) =>
      other is RoomSetup && other.play == play && other.seconds == seconds;

  @override
  int get hashCode => Object.hash(play, seconds);
}
