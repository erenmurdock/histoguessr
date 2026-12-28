import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/game_models.dart';
import '../../core/api/models/room_models.dart';
import '../../core/providers.dart';
import 'play_setup_controller.dart';

/// How many photos fit a room's settings (A13.5). Asked a moment after the
/// last change; null = replaced by a newer choice before it was asked. The
/// round time does not matter: callers keep it out of the key with
/// [poolKey]. An error does not block anybody, the server decides anyway.
final poolCountProvider = FutureProvider.autoDispose
    .family<FreeGameCount?, RoomSettings>((ref, key) async {
      final due = Completer<bool>();
      final wait = Timer(ref.read(countDebounceProvider), () {
        due.complete(true);
      });
      ref.onDispose(() {
        wait.cancel();
        if (!due.isCompleted) due.complete(false);
      });
      if (!await due.future) return null;
      return ref.read(gameApiProvider).countFreeGameImages(key.filters);
    }, retry: (retryCount, error) => null);

RoomSettings poolKey(RoomSettings settings) =>
    RoomSettings(filters: settings.filters);
