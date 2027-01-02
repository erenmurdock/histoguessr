import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/realtime/supabase_room_channel.dart';
import 'realtime_room_bell.dart';
import 'room_bell.dart';

/// Time since the app started, independent of the device's wall clock.
final roomElapsedProvider = Provider<Duration Function()>((ref) {
  final watch = Stopwatch()..start();
  return () => watch.elapsed;
});

final roomBellProvider = Provider<RoomBell>(
  (ref) => RealtimeRoomBell(
    SupabaseRoomChannels.fromClient(ref.watch(supabaseClientProvider)),
    ref.watch(roomElapsedProvider),
  ),
);

/// Calls back when the tab comes to the front; returns the function that
/// stops listening.
typedef WakeListener = void Function() Function(void Function() onWake);

final roomWakeProvider = Provider<WakeListener>(
  (ref) => (onWake) {
    final listener = AppLifecycleListener(onShow: onWake, onResume: onWake);
    return listener.dispose;
  },
);
