import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_room_theme.dart';
import '../theme/app_spacing.dart';
import 'app_button.dart';

/// White window over a page (A13.5). [title] is announced as a heading.
class PageDialog extends StatelessWidget {
  const PageDialog({
    super.key,
    required this.title,
    required this.children,
    required this.maxWidth,
    this.sheet = false,
  });

  final String title;
  final List<Widget> children;
  final double maxWidth;

  /// Phone: across the whole width at the lower edge, as high as needed.
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final body = SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.s20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppPageText.display(32)),
          ),
          const SizedBox(height: AppSpacing.s12),
          ...children,
        ],
      ),
    );
    if (sheet) {
      return Dialog(
        backgroundColor: AppColors.surface,
        alignment: Alignment.bottomCenter,
        insetPadding: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.card),
          ),
        ),
        child: SizedBox(
          width: double.infinity,
          child: SafeArea(child: body),
        ),
      );
    }
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(AppSpacing.s18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: body,
      ),
    );
  }
}

/// A question with two answers for players' pages: true = [confirmLabel],
/// false = [otherLabel], null = closed without an answer. The focus starts on
/// the harmless answer.
class AppConfirmDialog extends StatelessWidget {
  const AppConfirmDialog({
    super.key,
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.otherLabel,
    this.danger = false,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final String otherLabel;

  /// [confirmLabel] takes something away from somebody.
  final bool danger;

  @override
  Widget build(BuildContext context) => PageDialog(
    title: title,
    maxWidth: AppRoomSizes.confirmDialog,
    children: [
      Text(body, style: AppPageText.body(18, color: AppColors.textSecondary)),
      const SizedBox(height: AppSpacing.s20),
      AppButton(
        key: const ValueKey('confirm-yes'),
        label: confirmLabel,
        variant: danger
            ? AppButtonVariant.dangerOutlined
            : AppButtonVariant.primary,
        size: AppButtonSize.page,
        height: AppPageSizes.buttonNavyHeight,
        fontSize: AppPageSizes.buttonNavyText,
        fullWidth: true,
        onPressed: () => Navigator.of(context).pop(true),
      ),
      const SizedBox(height: AppSpacing.s10),
      AppButton(
        key: const ValueKey('confirm-other'),
        label: otherLabel,
        variant: AppButtonVariant.outlined,
        size: AppButtonSize.page,
        height: AppPageSizes.buttonNavyHeight,
        fontSize: AppPageSizes.buttonNavyText,
        fullWidth: true,
        onPressed: () => Navigator.of(context).pop(false),
      ),
    ],
  );
}
