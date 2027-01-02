import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/game_models.dart';
import '../../core/providers.dart';
import 'play_setup_state.dart';

/// An era or the "AI" type with fewer photos than this is not offered on
/// `/oyna` and `/oda`: five or six photos would give the same game again and
/// again. The ONE place of this number. Options come back by themselves as
/// photos are published.
const int minPhotosToOffer = 20;

/// Longest wait for the counts; options not counted by then are offered.
final offerTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 3),
);

/// Which options are worth offering. The lists of the admin panel do not use
/// it: an almost empty era is the one that needs new photos.
class FilterAvailability {
  const FilterAvailability({this.fewEras = const {}, this.fewAi = false});

  /// Everything is offered.
  static const FilterAvailability all = FilterAvailability();

  /// Eras with too few photos.
  final Set<String> fewEras;

  /// Too few AI pictures. Then there is no choice between types at all, and
  /// the question goes.
  final bool fewAi;

  bool get hidesAny => fewAi || fewEras.isNotEmpty;

  /// The eras to offer out of [ids]; those in [keep] stay (an open room's
  /// present choice).
  List<String> eras(List<String> ids, {List<String> keep = const []}) => [
    for (final id in ids)
      if (!fewEras.contains(id) || keep.contains(id)) id,
  ];

  /// The photo types to offer, empty = do not ask. [keep]: the room's present
  /// choice.
  List<PlayKind> kinds({PlayKind keep = PlayKind.all}) => [
    if (!fewAi || keep != PlayKind.all)
      for (final k in PlayKind.values)
        if (k != PlayKind.ai || !fewAi || keep == k) k,
  ];

  /// [setup] without the choices that are not offered (a remembered setup).
  PlaySetup sanitize(PlaySetup setup) => setup.copyWith(
    eraIds: eras(setup.eraIds),
    kind: fewAi ? PlayKind.all : setup.kind,
  );
}

/// Key of [filterAvailabilityProvider].
String availabilityKey(FilterOptions options) => options.eraIds.join(',');

/// Counts every era of the key and the AI pictures, all at once. A count that
/// fails or is late offers its option; what the page shows never changes
/// afterwards. Kept for the session once every count is in.
final filterAvailabilityProvider = FutureProvider.autoDispose
    .family<FilterAvailability, String>((ref, key) async {
      // Nobody need watch it while it counts.
      final link = ref.keepAlive();
      final api = ref.read(gameApiProvider);
      final tooLate = Completer<FreeGameCount?>();
      final timer = Timer(
        ref.read(offerTimeoutProvider),
        () => tooLate.complete(null),
      );
      ref.onDispose(timer.cancel);
      var complete = true;
      Future<bool> few(FreeGameFilters filters) async {
        try {
          final c = await Future.any([
            api.countFreeGameImages(filters),
            tooLate.future,
          ]);
          if (c != null) return c.count < minPhotosToOffer;
        } on Object {
          // Offered; the server decides when the game is made.
        }
        complete = false;
        return false;
      }

      final ids = key.isEmpty ? const <String>[] : key.split(',');
      final answers = await Future.wait([
        few(const FreeGameFilters(kind: 'ai')),
        for (final id in ids) few(FreeGameFilters(eraIds: [id])),
      ]);
      timer.cancel();
      if (!complete) link.close();
      return FilterAvailability(
        fewAi: answers.first,
        fewEras: {
          for (final (i, id) in ids.indexed)
            if (answers[i + 1]) id,
        },
      );
    }, retry: (retryCount, error) => null);

/// Tiles per row when [count] tiles take one or two rows of at most [most]:
/// two rows hold (nearly) equally many.
int evenColumns(int count, int most) =>
    count <= most ? (count < 1 ? 1 : count) : (count / 2).ceil();

/// Share of the height for a question with [rows] rows of tiles (heading
/// included): two rows weigh about twice as much as one.
int questionFlex(int rows) => 2 * rows + 1;
