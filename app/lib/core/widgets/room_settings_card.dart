import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_spacing.dart';
import 'focus_ring_ground.dart';
import 'text_link.dart';

/// The room's settings on navy (A13.5): one row each, spread over the height;
/// [compact] (phone, the size of two seats) says them in two lines instead.
class RoomSettingsCard extends StatelessWidget {
  const RoomSettingsCard({
    super.key,
    required this.title,
    required this.rows,
    required this.changeLabel,
    required this.onChange,
    this.compactLines,
  });

  final String title;

  /// Name and value.
  final List<(String, String)> rows;
  final String changeLabel;

  /// Null: only the owner changes settings.
  final VoidCallback? onChange;

  /// Set = the phone card.
  final List<String>? compactLines;

  @override
  Widget build(BuildContext context) {
    final lines = compactLines;
    final change = onChange;
    final heading = Text(
      title,
      style: AppPageText.display(
        lines == null ? 27 : 20,
        color: AppColors.onDock,
      ),
    );
    final head = Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(fit: BoxFit.scaleDown, child: heading),
          ),
        ),
        if (change != null)
          TextLink(
            key: const ValueKey('room-settings-change'),
            label: changeLabel,
            semanticLabel: '$title, $changeLabel',
            onTap: change,
            onDark: true,
            fontSize: lines == null ? 16 : 15,
          ),
      ],
    );
    return FocusRingGround(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: lines == null
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s18,
                  vertical: AppSpacing.s10,
                ),
                child: Column(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppRoomSizes.leave,
                      ),
                      child: head,
                    ),
                    for (final (name, value) in rows)
                      Expanded(child: _row(name, value)),
                  ],
                ),
              )
            : Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.s10,
                  // The link brings its own height.
                  change == null ? AppSpacing.s10 : 0,
                  AppSpacing.s10,
                  AppSpacing.s10,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    head,
                    for (final line in lines)
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppPageText.body(
                          14,
                          weight: FontWeight.w600,
                          color: AppColors.roundDone,
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _row(String name, String value) => MergeSemantics(
    child: Container(
      constraints: const BoxConstraints(minHeight: AppRoomSizes.settingsRow),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.dockRaised)),
      ),
      child: Row(
        children: [
          Text(name, style: AppPageText.body(17, color: AppColors.roundDone)),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppPageText.body(
                17,
                weight: FontWeight.w700,
                color: AppColors.onDock,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
