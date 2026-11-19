import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'admin_sidebar.dart';

/// Page frame of the admin panel (A8.1b): side menu on the left (a strip on
/// top below [AppSizes.adminSidebarBreakpoint]), content on the right with
/// 28 px above/below and 32 px at the sides (16 px on narrow windows).
/// [title] is the page heading; [action] sits to its right (wraps below it
/// when there is no room).
class AdminScaffold extends StatelessWidget {
  const AdminScaffold({
    super.key,
    required this.sidebar,
    required this.title,
    required this.child,
    this.action,
  });

  /// Built for the current layout (`horizontal` = narrow strip).
  final AdminSidebar Function(bool horizontal) sidebar;
  final String title;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= AppSizes.adminSidebarBreakpoint;
          final padding = EdgeInsets.symmetric(
            vertical: AppSpacing.s28,
            horizontal: wide ? AppSpacing.s32 : AppSizes.pagePaddingMobile,
          );
          final content = SingleChildScrollView(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.s16,
                  runSpacing: AppSpacing.s16,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: AppTextStyles.adminTitle),
                    ),
                    ?action,
                  ],
                ),
                const SizedBox(height: AppSpacing.s20),
                child,
              ],
            ),
          );
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sidebar(false),
                Expanded(child: content),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              sidebar(true),
              Expanded(child: content),
            ],
          );
        },
      ),
    );
  }
}
