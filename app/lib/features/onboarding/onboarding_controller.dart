import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'onboarding_storage.dart';

final onboardingStorageProvider = Provider<OnboardingStorage>(
  (ref) => const SharedPrefsOnboardingStorage(),
);

/// Whether the first-game tour was seen: null while the flag is read.
final onboardingSeenProvider = NotifierProvider<OnboardingSeen, bool?>(
  OnboardingSeen.new,
);

class OnboardingSeen extends Notifier<bool?> {
  @override
  bool? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    final seen = await ref.read(onboardingStorageProvider).isSeen();
    if (!ref.mounted) return;
    // A tour closed before the read finished already counts as seen.
    state = state == true ? true : seen;
  }

  /// The player saw (or skipped) the tour: remembered from now on.
  Future<void> markSeen() async {
    state = true;
    await ref.read(onboardingStorageProvider).markSeen();
  }
}
