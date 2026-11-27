import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/profile/my_profile_providers.dart';
import 'profile_setup_screen.dart';

/// Sends a permanent account that has not chosen its nickname yet to the
/// one-time setup step (A11.0a), then back to [location]. Wraps `/oyna`,
/// `/gunluk` and `/profil` only (never a running game or the admin panel).
/// Guests and loading / failed reads are let through: the page itself works
/// without the name.
class NicknameSetupGuard extends ConsumerStatefulWidget {
  const NicknameSetupGuard({
    super.key,
    required this.location,
    required this.child,
  });

  /// Where to come back to (a sanitised return path).
  final String location;
  final Widget child;

  @override
  ConsumerState<NicknameSetupGuard> createState() => _NicknameSetupGuardState();
}

class _NicknameSetupGuardState extends ConsumerState<NicknameSetupGuard> {
  bool _sent = false;

  @override
  Widget build(BuildContext context) {
    final row = ref.watch(currentMyProfileProvider).value;
    if (row != null && row.needsSetup && !_sent) {
      _sent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(profileSetupLocation(widget.location));
      });
    }
    return widget.child;
  }
}
