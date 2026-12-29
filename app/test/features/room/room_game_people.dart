import 'room_test_env.dart';

const gameNames = [
  'Defne',
  'Zeynep',
  'Kaan',
  'Mert',
  'Elif',
  'Can',
  'Ada',
  'Büyükanne Şükriye H.',
  'WWWWWWWWWWWWWWWWWWWW',
];

/// Guesses around Berlin, by place in [RoomEnv.people].
const gamePoints = [
  (52.0, 21.0),
  (48.2, 16.4),
  (53.5, 10.0),
  (50.1, 14.4),
  (48.8, 2.3),
  (41.0, 29.0),
  (59.3, 18.0),
  (40.4, -3.7),
  (55.7, 12.5),
  (45.4, 12.3),
];

/// A game with written results: Berlin 1989 in every round.
extension GamePeople on RoomEnv {
  /// [count] people with this page's own player among them: everybody except
  /// the owner "owner" and [user] is played by the test.
  List<String> seatPeople(int count, {List<String> names = gameNames}) {
    final s = server;
    s.leave('owner', 'moved');
    s.closed = false;
    final all = <String>[];
    // [user] sits where the test puts them.
    for (var i = 0; i < count; i++) {
      final mine = i == (user == 'owner' ? 0 : 1);
      final id = mine ? user : 'p$i';
      s.enter(
        id,
        name: mine ? 'Eren' : names[i > 1 || user == 'owner' ? i - 1 : i],
        avatarId: mine ? 10 : const [4, 5, 9, 2, 11, 7, 1, 8, 12, 3][i],
        guest: i.isOdd,
        ready: true,
      );
      all.add(id);
    }
    s
      ..scoring = (who, round) {
        final i = all.indexOf(who);
        return (
          year: 4700 - (i * 830 + round * 370) % 3300,
          place: 4300 - (i * 610 + round * 910) % 3700,
          yearError: (i * 3 + round) % 11,
          km: 90.0 + (i * 217 + round * 131) % 1900,
        );
      }
      ..answers = (round) => {
        'year_min': 1989,
        'year_max': 1989,
        'lat': 52.52,
        'lng': 13.4,
        'location_label_tr': 'Berlin, Almanya',
        'location_label_en': 'Berlin, Germany',
        'result_title_tr': 'Berlin Duvarı',
        'result_title_en': 'Berlin Wall',
        'author': 'Raphaël Thiémard',
        'license': 'CC BY-SA 2.0',
      };
    return all;
  }

  /// [who] guesses, each somewhere else.
  void guesses(Iterable<String> who, List<String> all) {
    for (final id in who) {
      final (lat, lng) = gamePoints[all.indexOf(id)];
      server.guess(id, year: 1980 + all.indexOf(id), lat: lat, lng: lng);
    }
  }

  void everybodySeen(List<String> all) {
    for (final id in all) {
      server.seen(id);
    }
  }
}
