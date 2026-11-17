// Developer-only start-up for DEV_PAGE=api: validates the config (refusing
// secret keys), initialises Supabase, then shows the API page.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/supabase_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import 'api_page.dart';

class ApiBootstrap extends StatefulWidget {
  const ApiBootstrap({super.key, this.init});

  /// Injected in tests; defaults to config validation + Supabase.initialize.
  final Future<void> Function()? init;

  static Future<void> defaultInit() async {
    final config = SupabaseConfig.fromEnvironment();
    await sb.Supabase.initialize(
      url: config.url,
      publishableKey: config.publishableKey,
    );
  }

  @override
  State<ApiBootstrap> createState() => _ApiBootstrapState();
}

class _ApiBootstrapState extends State<ApiBootstrap> {
  late final Future<void> _ready = (widget.init ?? ApiBootstrap.defaultInit)();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Padding(
              padding: const EdgeInsets.all(AppSpacing.s24),
              child: Text(
                '${snap.error}',
                key: const ValueKey('config-error'),
                style: AppTextStyles.body.copyWith(color: AppColors.danger),
              ),
            ),
          );
        }
        return const ApiPage();
      },
    );
  }
}
