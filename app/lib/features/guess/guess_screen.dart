import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/game_error.dart';
import '../../core/api/models/round_models.dart';
import '../../core/format/score_format.dart';
import '../../core/map/coordinate_format.dart';
import '../../core/map/guess_map.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_header.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/expanded_map_panel.dart';
import '../../core/widgets/hint_card_tile.dart';
import '../../core/widgets/image_kind_badge.dart';
import '../../core/widgets/info_pill.dart';
import '../../core/widgets/round_progress_dots.dart';
import '../../core/widgets/where_card.dart';
import '../../core/widgets/where_map_box.dart';
import '../../core/widgets/year_slider_card.dart';
import '../../core/widgets/zoomable_photo.dart';
import '../../core/year/year_scale.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/where_card_labels_l10n.dart';
import '../../l10n/year_slider_labels_l10n.dart';
import '../../l10n/zoomable_photo_labels_l10n.dart';
import 'guess_controller.dart';
import 'guess_providers.dart';
import 'guess_state.dart';
import 'round_result_panel.dart';

/// Guess screen (`/oyun/:gameId`): photo, year slider, map, hints, countdown.
class GuessScreen extends ConsumerStatefulWidget {
  const GuessScreen({super.key, required this.gameId});

  final String gameId;

  @override
  ConsumerState<GuessScreen> createState() => _GuessScreenState();
}

class _GuessScreenState extends ConsumerState<GuessScreen> {
  /// Place text of the current pin, reported by the map card.
  String? _place;

  /// Sizes derived from the window height (set in build).
  _Metrics _metrics = const _Metrics.relaxed();

  // Enlarged map panel (A5.3c). The level survives rounds (kept in memory for
  // the whole game, nothing is persisted). One map instance: the GlobalKey
  // moves the same WhereMapBox between the card and the panel.
  bool _mapOpen = false;
  int _mapLevel = AppSizes.guessMapPanelDefaultLevel;
  final GlobalKey _mapKey = GlobalKey(debugLabel: 'where-map');
  final GuessMapController _mapController = GuessMapController();
  final FocusNode _expandFocus = FocusNode(debugLabel: 'expand-map');

  GuessController get _controller =>
      ref.read(guessControllerProvider(widget.gameId).notifier);

  @override
  void dispose() {
    _expandFocus.dispose();
    super.dispose();
  }

  bool _isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppSizes.guessStackBreakpoint;

  void _setMapLevel(int level) => setState(() => _mapLevel = level);

  void _openMap() => setState(() => _mapOpen = true);

  /// The player closes the panel: focus returns to "Enlarge map".
  void _closeMap() {
    if (!_mapOpen) return;
    setState(() => _mapOpen = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _expandFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final s = ref.watch(guessControllerProvider(widget.gameId));

    // Submitting (by hand or by the countdown), the result or a new round
    // always closes the enlarged map.
    ref.listen(guessControllerProvider(widget.gameId), (prev, next) {
      if (next.phase != GuessPhase.playing && _mapOpen) {
        setState(() => _mapOpen = false);
      }
      if (next.phase == GuessPhase.result || next.phase == GuessPhase.loading) {
        _mapController.savedCamera = null; // next round starts on its region
      }
    });
    final panelOpen = _mapOpen && s.phase == GuessPhase.playing;

    // Same side padding as AppHeader on a phone-width screen.
    final sidePadding =
        AppSizes.screenSizeForWidth(MediaQuery.sizeOf(context).width) ==
            ScreenSize.compact
        ? AppSizes.pagePaddingMobile
        : AppSizes.pagePaddingDesktop;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(l, lang, s),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(
                  builder: (context, viewport) {
                    _metrics = _Metrics.forViewport(
                      viewport.maxHeight,
                      wide:
                          MediaQuery.sizeOf(context).width >=
                          AppSizes.guessStackBreakpoint,
                    );
                    return SingleChildScrollView(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppSizes.maxContentWidth,
                          ),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              sidePadding,
                              _Metrics.topPadding,
                              sidePadding,
                              _metrics.bottomPadding,
                            ),
                            child: _body(context, l, lang, s),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // Narrow layout: the map fills the body, the header (with the
                // clock) stays visible.
                if (panelOpen && !_isWide(context))
                  Positioned.fill(
                    child: ColoredBox(
                      color: AppColors.background,
                      child: Padding(
                        padding: EdgeInsets.all(sidePadding),
                        child: _mapPanel(l, lang, s, fullscreen: true),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- header -------------------------------------------------------------

  Widget _header(AppLocalizations l, String lang, GuessState s) {
    final meta = s.meta;
    final String? subtitle;
    if (meta == null) {
      subtitle = null;
    } else if (meta.isDaily && meta.dailyDate != null) {
      final date = DateTime.tryParse(meta.dailyDate!);
      subtitle = date == null
          ? l.guessSubtitleFree
          : l.guessSubtitleDaily(date);
    } else {
      subtitle = l.guessSubtitleFree;
    }

    final round = s.round;
    final game = s.game;
    final remaining = s.remaining;
    return AppHeader(
      trailingSpacing: AppSpacing.s12,
      // Wrap: on a narrow screen the subtitle drops under the logo.
      leading: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.s12,
        runSpacing: AppSpacing.s4,
        children: [
          const BrandLogo(),
          if (subtitle != null)
            Text(
              subtitle,
              style: AppTextStyles.labelSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: AppColors.textMuted,
              ),
            ),
        ],
      ),
      trailing: [
        if (round != null && game != null) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoPill(
                label: l.guessRoundLabel,
                value: l.guessRoundValue(round.roundNumber, game.roundCount),
              ),
              const SizedBox(width: AppSpacing.s8),
              RoundProgressDots(
                total: game.roundCount,
                current: round.roundNumber,
                semanticLabel: l.guessRoundProgressSemantic,
              ),
            ],
          ),
          InfoPill(
            label: l.guessScoreLabel,
            value: formatScore(game.totalScore, lang),
          ),
          if (remaining != null &&
              (s.phase == GuessPhase.playing ||
                  s.phase == GuessPhase.submitting))
            InfoPill(
              label: '',
              value: _clockText(remaining),
              icon: LucideIcons.clock,
              highlighted: true,
              semanticLabel: l.guessTimeSemantic(
                _seconds(remaining) ~/ 60,
                _seconds(remaining) % 60,
              ),
            ),
        ],
      ],
    );
  }

  static int _seconds(Duration d) => (d.inMilliseconds + 999) ~/ 1000;

  static String _clockText(Duration d) {
    final total = _seconds(d);
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  // ---- body ---------------------------------------------------------------

  Widget _body(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    switch (s.phase) {
      case GuessPhase.failed:
        return _CenteredCard(
          child: _FailedView(
            message: s.error == null ? '' : l.messageFor(s.error!),
            retryLabel: l.guessRetry,
            onRetry: _controller.load,
          ),
        );
      case GuessPhase.finished:
        return _CenteredCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(l.guessFinishedTitle, style: AppTextStyles.title1),
              ),
              const SizedBox(height: AppSpacing.s12),
              Text(
                l.guessFinishedBody(formatScore(s.game?.totalScore ?? 0, lang)),
                style: AppTextStyles.bodyLarge,
              ),
            ],
          ),
        );
      case GuessPhase.loading:
        return _CenteredCard(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: AppSizes.icon18,
                height: AppSizes.icon18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpacing.s12),
              Text(l.guessLoading, style: AppTextStyles.body),
            ],
          ),
        );
      case GuessPhase.playing:
      case GuessPhase.submitting:
      case GuessPhase.result:
        return _game(context, l, lang, s);
    }
  }

  Widget _game(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    final round = s.round!;
    final left = _leftColumn(l, lang, s, round);
    final right = _rightColumn(context, l, lang, s);
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            MediaQuery.sizeOf(context).width < AppSizes.guessStackBreakpoint;
        if (stacked) {
          return Column(
            key: const ValueKey('guess-stacked'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: AppSpacing.s20),
              right,
            ],
          );
        }
        final photoWidth = _metrics.photoWidth(
          constraints.maxWidth - AppSizes.guessSidebarWidth - AppSpacing.s24,
        );
        // Photo + sidebar stay together (gap 24) and are centred as a block.
        return Row(
          key: const ValueKey('guess-columns'),
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: photoWidth, child: left),
            const SizedBox(width: AppSpacing.s24),
            SizedBox(width: AppSizes.guessSidebarWidth, child: right),
          ],
        );
      },
    );
  }

  Widget _leftColumn(
    AppLocalizations l,
    String lang,
    GuessState s,
    RoundView round,
  ) {
    final urls = ref.watch(imageUrlBuilderProvider);
    final real = round.image.kind != 'ai';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final wideOpen =
                _mapOpen && s.phase == GuessPhase.playing && _isWide(context);
            final fraction = AppSizes.guessMapPanelFractions[_mapLevel];
            // PhotoFrame is 3:2; the panel is a fraction of the photo area.
            final photoHeight = box.maxWidth / (3 / 2);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                ZoomablePhoto(
                  key: ValueKey('photo-${round.roundId}'),
                  image: ref.watch(guessImageProviderProvider)(
                    round.image.urlFor(urls),
                  ),
                  labels: l.zoomablePhotoLabels,
                  semanticLabel: l.guessPhotoSemantic,
                  controlsAtLeft: wideOpen,
                  topLeft: ImageKindBadge(
                    kind: real ? ImageKind.real : ImageKind.ai,
                    label: real ? l.guessKindReal : l.guessKindAi,
                  ),
                ),
                if (wideOpen)
                  Positioned(
                    right: AppSizes.guessMapPanelInset,
                    bottom: AppSizes.guessMapPanelInset,
                    child: _mapPanel(
                      l,
                      lang,
                      s,
                      size: Size(
                        box.maxWidth * fraction,
                        photoHeight * fraction,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.s12),
        Text(
          l.guessPhotoTip,
          style: AppTextStyles.labelSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: AppColors.textMuted,
          ),
        ),
        if (s.hints.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s16),
          Semantics(
            header: true,
            child: Text(l.guessHintsTitle, style: AppTextStyles.title3),
          ),
          const SizedBox(height: AppSpacing.s10),
          for (final hint in s.hints) ...[
            HintCardTile(
              key: ValueKey('hint-${hint.position}'),
              number: hint.position,
              title: lang == 'tr' ? hint.titleTr : hint.titleEn,
              body: lang == 'tr' ? hint.bodyTr : hint.bodyEn,
              semanticLabel: l.guessHintSemantic(
                hint.position,
                lang == 'tr' ? hint.titleTr : hint.titleEn,
                lang == 'tr' ? hint.bodyTr : hint.bodyEn,
              ),
            ),
            const SizedBox(height: AppSpacing.s10),
          ],
        ],
      ],
    );
  }

  Widget _rightColumn(
    BuildContext context,
    AppLocalizations l,
    String lang,
    GuessState s,
  ) {
    if (s.phase == GuessPhase.result) {
      return RoundResultPanel(
        result: s.result,
        isLastRound: s.isLastRound,
        onNext: _controller.nextRound,
        languageCode: lang,
        errorText: s.actionError == null ? null : l.messageFor(s.actionError!),
      );
    }

    final clock = ref.read(clockProvider);
    final submitting = s.phase == GuessPhase.submitting;
    final yearText = formatYear(s.year, bcLabel: l.eraBc, adLabel: l.eraAd);
    final selection = s.pin == null
        ? '$yearText · ${l.guessSelectionNoPin}'
        : (_place == null ? yearText : '$yearText · $_place');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YearSliderCard(
          year: s.year,
          maxYear: clock().year,
          onChanged: _controller.setYear,
          labels: l.yearSliderLabels,
          compact: _metrics.compact,
        ),
        const SizedBox(height: AppSpacing.s16),
        WhereCard(
          selected: s.pin,
          onChanged: _controller.setPin,
          labels: l.whereLabels,
          languageCode: lang,
          mapBuilder: ref.watch(guessMapBuilderProvider),
          mapAspectRatio: _metrics.mapAspectRatio,
          showHint: !_metrics.compact,
          regionId: s.meta?.regionId,
          controller: _mapController,
          mapKey: _mapKey,
          mapExpanded: _mapOpen && s.phase == GuessPhase.playing,
          expandFocusNode: _expandFocus,
          onExpand: s.phase == GuessPhase.playing ? _openMap : null,
          onPlaceChanged: (text) {
            if (mounted && text != _place) setState(() => _place = text);
          },
        ),
        const SizedBox(height: AppSpacing.s16),
        Row(
          children: [
            if (s.showHintButton) ...[
              AppButton(
                label: l.guessHintButton,
                suffixLabel: l.guessHintCost,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.large,
                leadingIcon: LucideIcons.lightbulb,
                leadingIconColor: AppColors.accent,
                onPressed: s.canRevealHint ? _controller.revealHint : null,
              ),
              const SizedBox(width: AppSpacing.s10),
            ],
            Expanded(
              child: AppButton(
                label: submitting ? l.guessSubmitting : l.guessSubmit,
                size: AppButtonSize.large,
                fullWidth: true,
                trailingIcon: LucideIcons.arrowRight,
                onPressed: s.canSubmit ? () => _controller.submit() : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s12),
        Text.rich(
          TextSpan(
            style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
            children: [
              TextSpan(text: '${l.guessSelectionLabel} '),
              TextSpan(
                text: selection,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          key: const ValueKey('selection-line'),
          maxLines: _metrics.compact ? 1 : null,
          overflow: _metrics.compact ? TextOverflow.ellipsis : null,
        ),
        if (s.actionError != null) ...[
          const SizedBox(height: AppSpacing.s12),
          _InlineError(error: s.actionError!),
        ],
      ],
    );
  }
}

extension on _GuessScreenState {
  /// The enlarged panel: the same [WhereMapBox] (same GlobalKey) the card
  /// shows while closed.
  Widget _mapPanel(
    AppLocalizations l,
    String lang,
    GuessState s, {
    Size? size,
    bool fullscreen = false,
  }) {
    final wl = l.whereLabels;
    final pin = s.pin;
    final String value;
    if (pin == null) {
      value = wl.noPin;
    } else {
      final coords = formatCoordinate(pin, wl.coordinates);
      value = _place == null ? coords : '$_place, $coords';
    }
    final last = AppSizes.guessMapPanelFractions.length - 1;
    return ExpandedMapPanel(
      labels: l.expandedMapPanelLabels,
      size: size,
      showSizeButtons: !fullscreen,
      onClose: _closeMap,
      onLarger: _mapLevel < last ? () => _setMapLevel(_mapLevel + 1) : null,
      onSmaller: _mapLevel > 0 ? () => _setMapLevel(_mapLevel - 1) : null,
      child: WhereMapBox(
        key: _mapKey,
        config: buildWhereMapConfig(
          selected: s.pin,
          result: null,
          regionId: s.meta?.regionId,
          languageCode: lang,
          onChanged: _controller.setPin,
        ),
        mapBuilder: ref.watch(guessMapBuilderProvider),
        controller: _mapController,
        semanticLabel: wl.mapSemanticLabel,
        semanticValue: value,
        semanticHint: wl.mapSemanticHint,
        zoomInLabel: wl.zoomIn,
        zoomOutLabel: wl.zoomOut,
        interactive: true,
        onDropAtCenter: _controller.setPin,
        focusRingInside: true,
        borderRadius: AppRadius.r14,
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.error});

  final GameError error;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Semantics(
      liveRegion: true,
      child: Text(
        l.messageFor(error),
        key: const ValueKey('action-error'),
        style: AppTextStyles.caption.copyWith(color: AppColors.danger),
      ),
    );
  }
}

class _CenteredCard extends StatelessWidget {
  const _CenteredCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AppCard(child: child),
      ),
    );
  }
}

class _FailedView extends StatelessWidget {
  const _FailedView({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            key: const ValueKey('load-error'),
            style: AppTextStyles.body.copyWith(color: AppColors.danger),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        AppButton(
          label: retryLabel,
          onPressed: onRetry,
          variant: AppButtonVariant.secondary,
        ),
      ],
    );
  }
}

/// Window-height dependent sizes of the wide (two column) layout: the photo
/// keeps 3:2 but is limited so photo + tip fit the viewport; when the 380 px
/// column would not fit, the map box gets flatter and, if that is not enough,
/// the cards drop their explanatory lines (compact). Below the limits the page
/// simply scrolls.
class _Metrics {
  const _Metrics({
    required this.bottomPadding,
    required this.mapAspectRatio,
    required this.photoMaxHeight,
    required this.compact,
  });

  const _Metrics.relaxed()
    : bottomPadding = AppSizes.pagePaddingDesktop,
      mapAspectRatio = _designMapAspect,
      photoMaxHeight = double.infinity,
      compact = false;

  static const double topPadding = AppSpacing.s20;
  static const double _compactBottomPadding = AppSpacing.s16;
  static const double _designMapAspect = 2;
  static const double _flattestMapAspect = 3.6;

  /// Flattest map accepted before the cards go compact.
  static const double _maxAspectBeforeCompact = 2.8;

  /// Height of the right column without the map box, measured (year card,
  /// map card chrome, buttons, two-line summary, gaps) plus a small margin;
  /// the compact value drops the two hint lines and one summary line.
  static const double _rightFixedHeight = 640;
  static const double _rightFixedHeightCompact = 552;

  /// Gap + room for two lines of tip text (40 px) under the photo.
  static const double _photoExtras = AppSpacing.s12 + 40;
  static const double _photoAspect = 3 / 2;
  static const double _minPhotoWidth = 320;

  final double bottomPadding;
  final double mapAspectRatio;
  final double photoMaxHeight;
  final bool compact;

  factory _Metrics.forViewport(double height, {required bool wide}) {
    if (!wide) return const _Metrics.relaxed();
    const mapWidth = AppSizes.guessSidebarWidth - 2 * AppSpacing.s20;

    double aspectFor(double bottom, double fixed) {
      final mapHeight = height - topPadding - bottom - fixed;
      if (mapHeight <= 0) return _flattestMapAspect;
      return (mapWidth / mapHeight).clamp(_designMapAspect, _flattestMapAspect);
    }

    var bottom = AppSizes.pagePaddingDesktop;
    var isCompact = false;
    var aspect = aspectFor(bottom, _rightFixedHeight);
    if (aspect > _maxAspectBeforeCompact) {
      isCompact = true;
      bottom = _compactBottomPadding;
      aspect = aspectFor(bottom, _rightFixedHeightCompact);
    }
    return _Metrics(
      bottomPadding: bottom,
      mapAspectRatio: aspect,
      photoMaxHeight: height - topPadding - bottom - _photoExtras,
      compact: isCompact,
    );
  }

  double photoWidth(double available) {
    if (photoMaxHeight.isInfinite) return available;
    final byHeight = photoMaxHeight * _photoAspect;
    return byHeight.clamp(_minPhotoWidth, double.infinity).clamp(0, available);
  }
}
