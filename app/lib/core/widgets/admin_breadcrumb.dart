import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

/// One step of an [AdminBreadcrumb]; no [onTap] = the current page.
class AdminCrumb {
  const AdminCrumb({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;
}

/// "Images / HG-0146" (A8.3c): 13 px muted; links have 44 px hit areas.
class AdminBreadcrumb extends StatelessWidget {
  const AdminBreadcrumb({super.key, required this.crumbs, required this.label});

  final List<AdminCrumb> crumbs;

  /// Accessible name of the whole trail.
  final String label;

  @override
  Widget build(BuildContext context) {
    final base = AppTextStyles.bodySmall.copyWith(
      fontSize: 13,
      color: AppColors.textMuted,
    );
    return Semantics(
      container: true,
      label: label,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < crumbs.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                child: Text('/', style: base),
              ),
            if (crumbs[i].onTap == null)
              Text(crumbs[i].label, style: base)
            else
              InteractiveSurface(
                semanticLabel: crumbs[i].label,
                role: SurfaceRole.link,
                onTap: crumbs[i].onTap,
                builder: (context, hovered) => Text(
                  crumbs[i].label,
                  style: base.copyWith(
                    color: hovered
                        ? AppColors.accentLight
                        : AppColors.textMuted,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
