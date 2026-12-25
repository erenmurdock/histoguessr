import 'package:flutter/material.dart';

import '../layout/form_factor.dart';
import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import 'developing_photo.dart';
import 'film_frame.dart';

/// The game screen before its first round is known (A12.4b): the same film
/// ground, an empty photo frame and the places of the cards, so opening a
/// game never flashes an empty light page.
class GameSkeleton extends StatelessWidget {
  const GameSkeleton({super.key, required this.label});

  /// Read by screen readers ("Oyun yükleniyor").
  final String label;

  @override
  Widget build(BuildContext context) {
    final form = GuessFormFactor.of(context);
    return Scaffold(
      backgroundColor: AppColors.film,
      body: Semantics(
        container: true,
        liveRegion: true,
        label: label,
        child: SafeArea(
          child: form == GuessFormFactor.mobilePortrait
              ? _portrait()
              : _columns(context, phone: form.isMobile),
        ),
      ),
    );
  }

  Widget _portrait() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: AppPageSizes.headerHeightPhone),
      const Expanded(flex: 3, child: FilmWaitSweep()),
      const SizedBox(height: AppSpacing.s12),
      Expanded(
        flex: 2,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s12),
          child: _box(AppColors.dock),
        ),
      ),
    ],
  );

  Widget _columns(BuildContext context, {required bool phone}) {
    final size = MediaQuery.sizeOf(context);
    final side = phone
        ? AppPageSizes.skeletonSidePhone
        : (size.width * AppSizes.desktopSideShare).clamp(
            AppSizes.desktopSideMin,
            AppSizes.desktopSideMax,
          );
    final photo = Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: AppColors.surface,
          width: AppPageSizes.frameWidth,
        ),
      ),
      child: const FilmWaitSweep(),
    );
    const gap = SizedBox(height: AppSpacing.s12);
    return Padding(
      padding: const EdgeInsets.all(AppSizes.desktopMargin),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: FilmFrame(
              perforations: size.height >= AppSizes.filmPerforationsMinHeight,
              child: photo,
            ),
          ),
          const SizedBox(width: AppSpacing.s16),
          SizedBox(
            width: side,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 2, child: _box(AppColors.dock)),
                gap,
                Expanded(flex: 4, child: _box(AppColors.dock)),
                gap,
                Expanded(flex: 5, child: _box(AppColors.dock)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
  );
}
