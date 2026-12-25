import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../profile/avatars.dart';
import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'avatar_image.dart';
import 'interactive_surface.dart';

/// The 12-avatar choice (A11.0a): round pictures, the selected one with an
/// accent ring and a check badge (not colour alone).
///
/// Keyboard: a radio group with ONE tab stop (the selected avatar). Arrow
/// keys move AND select (left / right by one, up / down by one row),
/// Home / End jump to the first / last; Enter / Space select the focused
/// one. The focus ring shows only after keyboard input. Every item is at
/// least 44 x 44.
class AvatarPicker extends StatefulWidget {
  const AvatarPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.groupLabel,
    required this.itemLabel,
    this.itemSize = AppSizes.avatarPickerItem,
    this.columns,
  });

  /// 1-12.
  final int selected;

  /// Null = disabled.
  final ValueChanged<int>? onChanged;

  /// Announced name of the group ("Avatar").
  final String groupLabel;

  /// Announced name of one avatar ("Avatar 3 / 12").
  final String Function(int id) itemLabel;

  final double itemSize;

  /// Fixed number of columns: the avatars grow or shrink to fill the width
  /// ([itemSize] is not used). Null = as many of [itemSize] as fit.
  final int? columns;

  @override
  State<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<AvatarPicker> {
  late final List<FocusNode> _nodes = [
    for (final id in avatarIds) FocusNode(debugLabel: 'avatar-$id'),
  ];
  int _columns = avatarCount;

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _select(int index) {
    final change = widget.onChanged;
    if (change == null) return;
    final id = avatarIds[index];
    if (id != widget.selected) change(id);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final current = _nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (current < 0 || widget.onChanged == null) return KeyEventResult.ignored;
    final last = avatarCount - 1;
    final key = event.logicalKey;
    final int next;
    if (key == LogicalKeyboardKey.arrowRight) {
      next = math.min(current + 1, last);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      next = math.max(current - 1, 0);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      next = current + _columns <= last ? current + _columns : current;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      next = current - _columns >= 0 ? current - _columns : current;
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = last;
    } else {
      return KeyEventResult.ignored;
    }
    if (next != current) {
      _select(next);
      _nodes[next].requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    const gap = AppSpacing.s12;
    final selectedIndex = avatarIds.indexOf(widget.selected);
    // Roving tab stop: only the selected avatar (or the first) is in the
    // Tab order.
    final tabIndex = selectedIndex < 0 ? 0 : selectedIndex;
    for (var i = 0; i < _nodes.length; i++) {
      _nodes[i].skipTraversal = i != tabIndex;
    }
    return Semantics(
      container: true,
      label: widget.groupLabel,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final fixed = widget.columns;
            final width = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : (widget.itemSize + gap) * (fixed ?? avatarCount) - gap;
            // A hair less than the exact share, so rounding never pushes an
            // item to a new row.
            final size = fixed == null
                ? widget.itemSize
                : (width + gap) / fixed - gap - 0.01;
            _columns =
                fixed ?? math.max(1, ((width + gap) / (size + gap)).floor());
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < avatarCount; i++)
                  _AvatarChoice(
                    key: ValueKey('avatar-choice-${avatarIds[i]}'),
                    avatarId: avatarIds[i],
                    size: size,
                    selected: avatarIds[i] == widget.selected,
                    focusNode: _nodes[i],
                    label: widget.itemLabel(avatarIds[i]),
                    onTap: widget.onChanged == null
                        ? null
                        : () {
                            _select(i);
                            _nodes[i].requestFocus();
                          },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AvatarChoice extends StatelessWidget {
  const _AvatarChoice({
    super.key,
    required this.avatarId,
    required this.size,
    required this.selected,
    required this.focusNode,
    required this.label,
    required this.onTap,
  });

  final int avatarId;
  final double size;
  final bool selected;
  final FocusNode focusNode;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const ring = AppSizes.avatarSelectedRing;
    const badge = AppSizes.avatarCheckBadge;
    return InteractiveSurface(
      role: SurfaceRole.radio,
      selected: selected,
      semanticLabel: label,
      onTap: onTap,
      focusNode: focusNode,
      radius: size / 2,
      builder: (context, hovered) {
        final borderColor = selected
            ? AppColors.accentText
            : hovered
            ? AppColors.borderStrong
            : AppColors.border;
        final inset = selected ? ring : AppSizes.borderWidth;
        return SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surfaceRaised,
                  border: Border.all(
                    color: borderColor,
                    width: selected ? ring : AppSizes.borderWidth,
                  ),
                ),
                padding: EdgeInsets.all(inset),
                child: AvatarImage(avatarId: avatarId, size: size - 2 * inset),
              ),
              if (selected)
                Positioned(
                  right: -AppSpacing.s4 / 2,
                  bottom: -AppSpacing.s4 / 2,
                  child: Container(
                    key: const ValueKey('avatar-check'),
                    width: badge,
                    height: badge,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.accentText,
                      border: Border.all(
                        color: AppColors.surface,
                        width: AppSizes.borderWidth * 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      LucideIcons.check,
                      size: AppSizes.avatarCheckIcon,
                      color: AppColors.onDock,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
