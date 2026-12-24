import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';
import 'avatar_image.dart';

/// Profile header card (A7.3): round avatar (A11.0a: the chosen picture,
/// the initial when none is known), the display name in the display font
/// and the "playing since" line.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.initial,
    required this.name,
    required this.since,
    required this.avatarSemanticLabel,
    this.avatarId,
  });

  final String initial;

  /// The chosen avatar (1-12); null = show [initial].
  final int? avatarId;
  final String name;
  final String since;
  final String avatarSemanticLabel;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Semantics(
            label: avatarSemanticLabel,
            image: true,
            excludeSemantics: true,
            child: Container(
              width: AppSizes.profileAvatar,
              height: AppSizes.profileAvatar,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surfaceRaised,
                border: Border.all(
                  width: AppSizes.borderWidth,
                  color: AppColors.accentText,
                ),
              ),
              padding: avatarId == null
                  ? null
                  : const EdgeInsets.all(AppSizes.borderWidth),
              child: avatarId == null
                  ? Text(
                      initial,
                      style: AppTextStyles.title1.copyWith(
                        color: AppColors.accentText,
                      ),
                    )
                  : AvatarImage(
                      avatarId: avatarId,
                      size: AppSizes.profileAvatar - 2 * AppSizes.borderWidth,
                    ),
            ),
          ),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.title1,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  since,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
