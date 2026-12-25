import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'flap_number.dart';

/// One profile number (A7.3, A12.4b): the value on split flaps over its
/// label, on navy.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.semanticValue,
    this.small = false,
  });

  final String label;

  /// Digits (and separators) on the flaps.
  final String value;

  /// Read instead of [value] ("3 gün").
  final String? semanticValue;

  /// Phone and narrow windows.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final height = small
        ? AppPageSizes.profileFlapPhone
        : AppPageSizes.profileFlap;
    return Semantics(
      container: true,
      label: '$label: ${semanticValue ?? value}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: small ? AppSpacing.s12 : AppSpacing.s18,
          vertical: small ? AppSpacing.s10 : AppSpacing.s16,
        ),
        decoration: BoxDecoration(
          color: AppColors.dock,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FlapBoard(
              text: value,
              semanticLabel: '',
              height: height,
              leafAspect: AppPageSizes.profileLeafMax / height,
            ),
            SizedBox(height: small ? AppSpacing.s8 : AppSpacing.s10),
            Text(
              label,
              style: AppPageText.body(16, color: AppColors.roundDone),
            ),
          ],
        ),
      ),
    );
  }
}
