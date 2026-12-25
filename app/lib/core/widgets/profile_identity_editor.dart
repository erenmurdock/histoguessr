import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'avatar_image.dart';
import 'avatar_picker.dart';

/// Labels of [ProfileIdentityEditor] (from l10n).
class ProfileIdentityLabels {
  const ProfileIdentityLabels({
    required this.avatarGroup,
    required this.avatarItem,
    required this.preview,
  });

  /// Announced name of the avatar grid ("Avatar").
  final String avatarGroup;

  /// "Avatar 3 / 12".
  final String Function(int id) avatarItem;

  /// "Selected avatar 3".
  final String Function(int id) preview;
}

/// Nickname + avatar editor body (A11.0a), shared by the one-time setup
/// screen and the profile settings: the full-body preview of the chosen
/// avatar, the [nameField] and the 12-avatar grid. Wide (≥ 520 px): preview
/// on the left; narrow: preview on top.
class ProfileIdentityEditor extends StatelessWidget {
  const ProfileIdentityEditor({
    super.key,
    required this.avatarId,
    required this.onAvatarChanged,
    required this.nameField,
    required this.labels,
    this.footer,
    this.showPreview = true,
    this.avatarColumns,
  });

  final int avatarId;

  /// Null = disabled (while saving).
  final ValueChanged<int>? onAvatarChanged;
  final Widget nameField;
  final ProfileIdentityLabels labels;

  /// Under the grid (change-rights line, errors).
  final Widget? footer;

  /// The large full-body preview (off where the page already shows the
  /// avatar, e.g. the profile card).
  final bool showPreview;

  /// Equal avatar rows that fill the width (see [AvatarPicker.columns]).
  final int? avatarColumns;

  static const double _sideBySide = 520;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _sideBySide;
        final itemSize = wide
            ? AppSizes.avatarPickerItem
            : AppSizes.avatarPickerItemCompact;
        final preview = Semantics(
          label: labels.preview(avatarId),
          image: true,
          excludeSemantics: true,
          child: Container(
            key: const ValueKey('avatar-preview'),
            width: AppSizes.avatarPreview,
            height: AppSizes.avatarPreview,
            decoration: BoxDecoration(
              color: AppColors.surfaceRaised,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.borderStrong,
                width: AppSizes.borderWidth,
              ),
            ),
            child: ClipOval(
              child: AvatarFullImage(
                avatarId: avatarId,
                size: AppSizes.avatarPreview,
              ),
            ),
          ),
        );
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            nameField,
            const SizedBox(height: AppSpacing.s20),
            Text(
              labels.avatarGroup,
              style: AppTextStyles.label.copyWith(
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.s10),
            AvatarPicker(
              selected: avatarId,
              onChanged: onAvatarChanged,
              groupLabel: labels.avatarGroup,
              itemLabel: labels.avatarItem,
              itemSize: itemSize,
              columns: avatarColumns,
            ),
            if (footer != null) ...[
              const SizedBox(height: AppSpacing.s16),
              footer!,
            ],
          ],
        );
        if (!showPreview) return controls;
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(child: preview),
              const SizedBox(height: AppSpacing.s20),
              controls,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            preview,
            const SizedBox(width: AppSpacing.s24),
            Expanded(child: controls),
          ],
        );
      },
    );
  }
}
