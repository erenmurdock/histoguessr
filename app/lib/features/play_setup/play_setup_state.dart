import 'dart:convert';

import '../../core/api/models/game_models.dart';

/// Image kind filter of the Free Play setup.
enum PlayKind {
  all(null),
  real('real'),
  ai('ai');

  const PlayKind(this.wire);

  /// Value sent as `p_kind` (null = both).
  final String? wire;
}

/// Round time limit of the Free Play setup.
enum PlayTime {
  none(null),
  twoMinutes(120),
  oneMinute(60),
  thirtySeconds(30);

  const PlayTime(this.seconds);

  /// Value sent as `p_round_time_limit_seconds` (null = untimed).
  final int? seconds;
}

/// The player's Free Play choices. Immutable. An empty era list means "all
/// eras" (the server reads null/empty the same way); a null region is the
/// world.
class PlaySetup {
  const PlaySetup({
    this.eraIds = const [],
    this.regionId,
    this.kind = PlayKind.all,
    this.time = PlayTime.none,
  });

  static const PlaySetup defaults = PlaySetup();

  final List<String> eraIds;
  final String? regionId;
  final PlayKind kind;
  final PlayTime time;

  bool get allEras => eraIds.isEmpty;

  /// Adds or removes [id]; the result follows the order of [order] (the
  /// server's era order). Removing the last era falls back to "all eras".
  PlaySetup toggleEra(String id, List<String> order) {
    final next = {...eraIds};
    if (!next.add(id)) next.remove(id);
    return copyWith(
      eraIds: [
        for (final e in order)
          if (next.contains(e)) e,
      ],
    );
  }

  PlaySetup clearEras() => copyWith(eraIds: const []);

  PlaySetup copyWith({
    List<String>? eraIds,
    Object? regionId = _keep,
    PlayKind? kind,
    PlayTime? time,
  }) => PlaySetup(
    eraIds: eraIds ?? this.eraIds,
    regionId: identical(regionId, _keep) ? this.regionId : regionId as String?,
    kind: kind ?? this.kind,
    time: time ?? this.time,
  );

  static const Object _keep = Object();

  /// Server filters for `count_free_game_images` / `create_free_game`.
  FreeGameFilters toFilters() => FreeGameFilters(
    eraIds: eraIds.isEmpty ? null : eraIds,
    regionId: regionId,
    kind: kind.wire,
  );

  /// Drops ids the server no longer lists (e.g. an era switched off).
  PlaySetup sanitized(FilterOptions options) => PlaySetup(
    eraIds: [
      for (final e in options.eraIds)
        if (eraIds.contains(e)) e,
    ],
    regionId: options.regionIds.contains(regionId) ? regionId : null,
    kind: kind,
    time: time,
  );

  String encode() => jsonEncode({
    'v': 1,
    'eras': eraIds,
    'region': regionId,
    'kind': kind.name,
    'time': time.name,
  });

  /// Null when [raw] is missing, not JSON or not shaped like [encode]'s output.
  static PlaySetup? tryDecode(String? raw) {
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final eras = json['eras'];
      final region = json['region'];
      if (eras is! List || eras.any((e) => e is! String)) return null;
      if (region != null && region is! String) return null;
      final kind = PlayKind.values.where((k) => k.name == json['kind']);
      final time = PlayTime.values.where((t) => t.name == json['time']);
      if (kind.isEmpty || time.isEmpty) return null;
      return PlaySetup(
        eraIds: List<String>.unmodifiable(eras.cast<String>()),
        regionId: region as String?,
        kind: kind.first,
        time: time.first,
      );
    } on Object {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is PlaySetup &&
      other.regionId == regionId &&
      other.kind == kind &&
      other.time == time &&
      other.eraIds.length == eraIds.length &&
      [for (var i = 0; i < eraIds.length; i++) eraIds[i] == other.eraIds[i]]
          .every((b) => b);

  @override
  int get hashCode => Object.hash(regionId, kind, time, Object.hashAll(eraIds));
}
