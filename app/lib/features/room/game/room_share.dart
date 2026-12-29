/// The text shared after a room game (A13.6): names and totals, no answer
/// and no room code.
String buildRoomShareText({
  required String heading,
  required List<({int rank, String name, String total})> ranking,
  required String site,
}) => [
  heading,
  for (final r in ranking) '${r.rank}. ${r.name} ${r.total}',
  site,
].join('\n');
