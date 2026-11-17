import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/map/guess_map.dart';
import '../../core/map/maplibre_guess_map.dart';

/// Wall clock; tests inject a fake. Never trusted for the deadline on its own:
/// the controller adds the offset to the server's `server_now`.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Starts a repeating tick and returns the function that stops it. Tests
/// replace it to drive time by hand.
typedef TickScheduler = void Function() Function(void Function() onTick);

final tickSchedulerProvider = Provider<TickScheduler>((ref) {
  return (onTick) {
    final timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      onTick();
    });
    return timer.cancel;
  };
});

/// The real map; widget tests override it with the fake one.
final guessMapBuilderProvider = Provider<GuessMapBuilder>(
  (ref) => MapLibreGuessMap.builder,
);

/// Turns an image URL into an [ImageProvider]; widget and golden tests
/// replace it with an in-memory image.
final guessImageProviderProvider = Provider<ImageProvider Function(Uri)>(
  (ref) =>
      (uri) => NetworkImage(uri.toString()),
);

/// How often the round result looks again (1.2 s apart) for the place name of
/// a pin when the map has no label there yet (A5.4). Tests set 0 so no timer
/// is left pending.
final placeLookupRetriesProvider = Provider<int>((ref) => 2);
