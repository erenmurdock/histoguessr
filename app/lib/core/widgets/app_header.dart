import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';

class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    required this.leading,
    this.trailing = const [],
    this.trailingSpacing = AppSpacing.s8,
    this.dense = false,
  });

  final Widget leading;
  final List<Widget> trailing;
  final double trailingSpacing;

  /// Lower bar for short windows (A5.4): 10 instead of 20 px above and below.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final compact =
        AppSizes.screenSizeForWidth(MediaQuery.sizeOf(context).width) ==
        ScreenSize.compact;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: dense ? AppSpacing.s10 : AppSpacing.s20,
        horizontal: compact
            ? AppSizes.pagePaddingMobile
            : AppSizes.pagePaddingDesktop,
      ),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.border,
            width: AppSizes.borderWidth,
          ),
        ),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.s16,
              runSpacing: AppSpacing.s16,
              children: [
                leading,
                if (trailing.isNotEmpty)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: trailingSpacing,
                    runSpacing: trailingSpacing,
                    children: trailing,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
