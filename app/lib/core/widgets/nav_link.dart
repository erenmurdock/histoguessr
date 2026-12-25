import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'interactive_surface.dart';

class NavLink extends StatelessWidget {
  const NavLink({
    super.key,
    required this.label,
    required this.onTap,
    this.active = false,
    this.onDark = false,
    this.dense = false,
  });

  /// On the film top bar (A12.4b): white text.
  final bool onDark;

  /// Phone top bar: smaller text and less room at the sides.
  final bool dense;

  static const double _horizontalPadding = 14;

  final String label;
  final VoidCallback? onTap;
  final bool active;

  /// Width of [label] in bold, so the active state (700) does not move
  /// the neighbouring links.
  double _boldWidth(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      // Same merge as [Text] (the theme's default style may add e.g.
      // letter spacing), otherwise the box is too narrow and clips.
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style
            .merge(style.copyWith(fontWeight: FontWeight.w700)),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: label,
      onTap: onTap,
      role: SurfaceRole.link,
      selected: active,
      radius: 0,
      builder: (context, hovered) {
        final color = onDark
            ? AppColors.onDock
            : (hovered || active)
            ? AppColors.accentText
            : AppColors.textPrimary;
        final style = AppTextStyles.body.copyWith(
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: color,
          fontSize: dense ? AppPageSizes.navTextPhone : null,
        );
        return Padding(
          padding: EdgeInsets.symmetric(
            vertical: AppSpacing.s12,
            horizontal: dense
                ? AppPageSizes.navPaddingPhone
                : _horizontalPadding,
          ),
          // The bold width is always reserved, so switching the active link
          // does not move its neighbours; the underline sits in the bottom
          // padding and takes no space.
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: _boldWidth(context, style),
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: style,
                ),
              ),
              if (active)
                const Positioned(
                  key: ValueKey('nav-active-underline'),
                  left: 0,
                  right: 0,
                  bottom:
                      -(AppSizes.navActiveUnderlineGap +
                          AppSizes.navActiveUnderline),
                  height: AppSizes.navActiveUnderline,
                  child: ColoredBox(color: AppColors.accent),
                ),
            ],
          ),
        );
      },
    );
  }
}
