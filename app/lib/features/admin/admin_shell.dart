import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app_router.dart';
import '../../core/widgets/admin_sidebar.dart';
import '../../l10n/app_localizations.dart';

/// The admin side menu shared by the admin pages (A8.1b, A8.3c). "Images" is
/// the active entry; the others are not available yet. [go] moves to a route
/// (a page with unsaved changes asks before it does).
AdminSidebar adminSidebarFor(
  AppLocalizations l, {
  required bool horizontal,
  required void Function(String location) go,
}) {
  return AdminSidebar(
    horizontal: horizontal,
    brandTag: l.adminBrandTag,
    menuLabel: l.adminNavLabel,
    backLabel: l.adminBackToGame,
    onBack: () => go(AppRoutes.play),
    items: [
      AdminNavItem(
        icon: LucideIcons.image,
        label: l.adminNavImages,
        active: true,
        onTap: () => go(AppRoutes.admin),
      ),
      AdminNavItem(
        icon: LucideIcons.calendarDays,
        label: l.adminNavDaily,
        disabledHint: l.adminComingSoon,
      ),
      AdminNavItem(
        icon: LucideIcons.flag,
        label: l.adminNavReports,
        disabledHint: l.adminComingSoon,
      ),
      AdminNavItem(
        icon: LucideIcons.chartColumn,
        label: l.adminNavStats,
        disabledHint: l.adminComingSoon,
      ),
      AdminNavItem(
        icon: LucideIcons.slidersHorizontal,
        label: l.adminNavScoring,
        disabledHint: l.adminComingSoon,
      ),
    ],
  );
}
