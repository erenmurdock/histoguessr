import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/account_marker.dart';
import '../core/providers.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/widgets/app_card.dart';
import '../l10n/app_localizations.dart';
import 'supabase_init.dart';

/// Shows [child] once Supabase is initialised; a clear error page when the
/// configuration is missing or forbidden (the app does not start then).
class SupabaseGate extends StatefulWidget {
  const SupabaseGate({super.key, required this.child, this.init, this.loading});

  final Widget child;

  /// Shown while starting; default: a spinner.
  final WidgetBuilder? loading;

  /// Injected in tests; defaults to [ensureSupabaseInitialized].
  final Future<void> Function()? init;

  @override
  State<SupabaseGate> createState() => _SupabaseGateState();
}

class _SupabaseGateState extends State<SupabaseGate> {
  late final Future<void> _ready = (widget.init ?? ensureSupabaseInitialized)();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          final loading = widget.loading;
          if (loading != null) return loading(context);
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          final l = AppLocalizations.of(context);
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s24),
                  child: AppCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l.guessConfigErrorTitle,
                            style: AppTextStyles.title2,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s12),
                        Text(
                          '${snap.error}',
                          key: const ValueKey('config-error'),
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        return AccountMarkSync(child: widget.child);
      },
    );
  }
}

/// Keeps the mark for the static home page's menu in step with the session
/// (R1, [AccountMarker]), as long as a page of the app is open.
class AccountMarkSync extends ConsumerStatefulWidget {
  const AccountMarkSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AccountMarkSync> createState() => _AccountMarkSyncState();
}

class _AccountMarkSyncState extends ConsumerState<AccountMarkSync> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(authSnapshotProvider, (_, next) {
      // While loading or after an error the session is unknown: no change.
      if (next case AsyncData(:final value)) {
        unawaited(ref.read(accountMarkerProvider).sync(value));
      }
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
