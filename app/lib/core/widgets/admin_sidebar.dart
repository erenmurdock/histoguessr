import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'brand_logo.dart';
import 'interactive_surface.dart';

/// One entry of the admin side menu (A8.1b). A null [onTap] means "not
/// available yet": dimmed, not focusable, with [disabledHint] as tooltip.
class AdminNavItem {
  const AdminNavItem({
    required this.icon,
    required this.label,
    this.active = false,
    this.onTap,
    this.badgeCount,
    this.disabledHint,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  /// Accent number badge on the right (hidden when null or 0).
  final int? badgeCount;

  /// Shown as tooltip and read out while the item is disabled ("Soon").
  final String? disabledHint;
}

/// The admin menu (A8.1b): logo + tag, items, and a link back to the game.
/// [horizontal] turns it into a strip for narrow windows.
class AdminSidebar extends StatelessWidget {
  const AdminSidebar({
    super.key,
    required this.items,
    required this.brandTag,
    required this.backLabel,
    required this.onBack,
    required this.menuLabel,
    this.horizontal = false,
  });

  final List<AdminNavItem> items;
  final String brandTag;
  final String backLabel;
  final VoidCallback onBack;
  final String menuLabel;
  final bool horizontal;

  Widget _brand() => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.s10,
    children: [
      const BrandLogo(size: 22),
      Text(brandTag, style: AppTextStyles.adminBrandTag),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final back = AdminNavItem(
      icon: LucideIcons.arrowLeft,
      label: backLabel,
      onTap: onBack,
    );
    if (horizontal) {
      return Semantics(
        container: true,
        label: menuLabel,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.s12,
            horizontal: AppSizes.pagePaddingMobile,
          ),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: AppSizes.borderWidth,
                color: AppColors.border,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _brand(),
              const SizedBox(height: AppSpacing.s12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final item in [...items, back]) ...[
                      _AdminNavTile(item: item),
                      const SizedBox(width: AppSpacing.s6),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      label: menuLabel,
      child: Container(
        width: AppSizes.adminSidebarWidth,
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.s24,
          horizontal: AppSpacing.s16,
        ),
        decoration: const BoxDecoration(
          border: Border(
            right: BorderSide(
              width: AppSizes.borderWidth,
              color: AppColors.border,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.s12,
                bottom: AppSpacing.s16,
              ),
              child: Align(alignment: Alignment.centerLeft, child: _brand()),
            ),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.s6),
              _AdminNavTile(item: items[i], expand: true),
            ],
            const Spacer(),
            _AdminNavTile(item: back, expand: true),
          ],
        ),
      ),
    );
  }
}

class _AdminNavTile extends StatelessWidget {
  const _AdminNavTile({required this.item, this.expand = false});

  final AdminNavItem item;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final disabled = item.onTap == null;
    final hint = item.disabledHint;
    final semanticLabel = disabled && hint != null
        ? '${item.label}, $hint'
        : item.label;
    final tile = InteractiveSurface(
      semanticLabel: semanticLabel,
      onTap: item.onTap,
      selected: item.active,
      radius: AppRadius.button,
      builder: (context, hovered) {
        final active = item.active;
        final color = active
            ? AppColors.textPrimary
            : (hovered ? AppColors.textPrimary : AppColors.textSecondary);
        final count = item.badgeCount ?? 0;
        return Container(
          height: AppSizes.adminNavItemHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
          decoration: BoxDecoration(
            color: active
                ? AppColors.surfaceRaised
                : (hovered ? AppColors.surface : Colors.transparent),
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              width: AppSizes.borderWidth,
              color: active ? AppColors.borderStrong : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(
                item.icon,
                size: AppSizes.adminNavIcon,
                color: active ? AppColors.accentText : color,
              ),
              const SizedBox(width: AppSpacing.s10),
              if (expand)
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (active
                                ? AppTextStyles.adminNavActive
                                : AppTextStyles.adminNav)
                            .copyWith(color: color),
                  ),
                )
              else
                Text(
                  item.label,
                  maxLines: 1,
                  style:
                      (active
                              ? AppTextStyles.adminNavActive
                              : AppTextStyles.adminNav)
                          .copyWith(color: color),
                ),
              if (count > 0) ...[
                const SizedBox(width: AppSpacing.s8),
                Container(
                  constraints: const BoxConstraints(
                    minWidth: AppSizes.adminNavBadge,
                  ),
                  height: AppSizes.adminNavBadge,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s6,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '$count',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.onAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
    if (disabled && hint != null) {
      return Tooltip(message: hint, child: tile);
    }
    return tile;
  }
}
