import 'package:flutter/material.dart';

import '../profile/avatars.dart';
import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'app_button.dart';
import 'avatar_image.dart';
import 'text_link.dart';

/// "This is how you will look in the room" (A13.5): the avatar on light blue,
/// below it the name. A guest writes it here ([controller]); a member's
/// [name] comes from the profile ([note] says so). Takes the height it gets.
class RoomIdentityCard extends StatelessWidget {
  const RoomIdentityCard({
    super.key,
    required this.title,
    required this.avatarId,
    required this.name,
    required this.nameLabel,
    required this.changeLabel,
    required this.onChange,
    this.controller,
    this.focusNode,
    this.onNameChanged,
    this.onSubmitted,
    this.errorText,
    this.note,
    this.tall = false,
  });

  final String title;
  final int avatarId;
  final String name;
  final String nameLabel;
  final String changeLabel;
  final VoidCallback onChange;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onNameChanged;
  final VoidCallback? onSubmitted;
  final String? errorText;
  final String? note;

  /// A high window: the avatar grows along.
  final bool tall;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.card),
    child: ColoredBox(
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppRoomSizes.identityArea,
              ),
              child: ColoredBox(
                color: AppColors.roundDone,
                child: Stack(
                  children: [
                    Positioned(
                      right: AppSpacing.s6,
                      top: AppSpacing.s10,
                      bottom: 0,
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: tall
                                ? AppRoomSizes.identityAvatarTall
                                : AppRoomSizes.identityAvatar,
                          ),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Image.asset(
                              avatarAsset(avatarId, AvatarVariant.chest512),
                              fit: BoxFit.contain,
                              alignment: Alignment.bottomRight,
                              filterQuality: FilterQuality.medium,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: AppSpacing.s18,
                      top: AppSpacing.s16,
                      width: AppRoomSizes.identityTitle,
                      child: Text(
                        title,
                        style: AppPageText.display(25, height: 1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppSpacing.s12,
              horizontal: AppSpacing.s14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: controller == null ? _member() : _field()),
                    const SizedBox(width: AppSpacing.s8),
                    AppButton(
                      key: const ValueKey('identity-change'),
                      label: changeLabel,
                      variant: AppButtonVariant.outlined,
                      size: AppButtonSize.page,
                      height: AppRoomSizes.identityField,
                      fontSize: AppPageSizes.buttonOutlineText,
                      onPressed: onChange,
                    ),
                  ],
                ),
                if (errorText case final e?) ...[
                  const SizedBox(height: AppSpacing.s6),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      e,
                      style: AppPageText.body(15, color: AppColors.danger),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _member() => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppPageText.body(18, weight: FontWeight.w700, height: 1.25),
        ),
        if (note case final n?)
          Text(
            n,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppPageText.body(
              14,
              height: 1.25,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    ),
  );

  Widget _field() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.input),
      borderSide: BorderSide(width: AppPageSizes.outlineWidth, color: color),
    );
    return SizedBox(
      height: AppRoomSizes.identityField,
      child: Semantics(
        label: nameLabel,
        child: TextField(
          key: const ValueKey('identity-name'),
          controller: controller,
          focusNode: focusNode,
          onChanged: onNameChanged,
          onSubmitted: (_) => onSubmitted?.call(),
          textInputAction: TextInputAction.done,
          cursorColor: AppColors.accentText,
          style: AppPageText.body(18, weight: FontWeight.w600),
          decoration: InputDecoration(
            // Fills the height of the button beside it.
            constraints: const BoxConstraints.tightFor(
              height: AppRoomSizes.identityField,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s14,
              vertical: AppSpacing.s14,
            ),
            enabledBorder: border(
              errorText == null ? AppColors.fieldBorder : AppColors.danger,
            ),
            focusedBorder: border(
              errorText == null ? AppColors.accentText : AppColors.danger,
            ),
          ),
        ),
      ),
    );
  }
}

/// The same in one row (phone).
class RoomIdentityRow extends StatelessWidget {
  const RoomIdentityRow({
    super.key,
    required this.avatarId,
    required this.name,
    required this.nameLabel,
    required this.changeLabel,
    required this.onChange,
  });

  final int avatarId;
  final String name;

  /// "Your name in the room", or where a member's name comes from.
  final String nameLabel;
  final String changeLabel;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: AppRoomSizes.identityPhone),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s12,
      vertical: AppSpacing.s8,
    ),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Row(
      children: [
        AvatarImage(
          avatarId: avatarId,
          size: AppRoomSizes.identityPhoneAvatar,
          ground: AppColors.roundDone,
        ),
        const SizedBox(width: AppSpacing.s12),
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nameLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppPageText.body(
                    AppPageSizes.tileSub,
                    weight: FontWeight.w600,
                    height: 1.25,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppPageText.body(
                    18,
                    weight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: AppSizes.minTouchTarget),
          child: TextLink(
            key: const ValueKey('identity-change'),
            label: changeLabel,
            onTap: onChange,
            fontSize: 16,
            strong: true,
          ),
        ),
      ],
    ),
  );
}
