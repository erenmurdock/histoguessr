import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_router.dart';
import '../../core/format/score_format.dart';
import '../../core/legal/legal_page.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_opacity.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/film_photo_strip.dart';
import '../../core/widgets/flap_number.dart';
import '../../core/widgets/focus_ring_ground.dart';
import '../../core/widgets/option_grid.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/text_link.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/game_error_l10n.dart';
import '../../l10n/play_setup_l10n.dart';
import '../game_over/open_legal_page.dart';
import 'filter_availability.dart';
import 'play_setup_controller.dart';
import 'play_setup_state.dart';

/// Free Play setup (`/oyna`, design 01): era, region, photo type and round
/// time as equal tiles that fill the page; beside them (phone: in a fixed
/// bar) how many photos match and the start button.
class PlaySetupScreen extends ConsumerStatefulWidget {
  const PlaySetupScreen({super.key});

  /// Highest score of a 5-round game (5 × 10.000).
  static const int maxScore = 50000;

  @override
  ConsumerState<PlaySetupScreen> createState() => _PlaySetupScreenState();
}

class _PlaySetupScreenState extends ConsumerState<PlaySetupScreen> {
  /// The last known count: it stays on the board, dimmed, while a new one is
  /// on its way.
  int? _lastCount;

  AppLocalizations get _l => AppLocalizations.of(context);
  String get _lang => Localizations.localeOf(context).languageCode;
  PlaySetupController get _ctrl =>
      ref.read(playSetupControllerProvider.notifier);

  Size get _window => MediaQuery.sizeOf(context);

  /// Two columns, but the left card is too narrow for one row per question.
  bool get _narrow =>
      _contentWidth - _sideWidth - AppSpacing.s18 < AppPageSizes.playNarrowCard;

  /// [_narrow] in a low window: everything one step smaller, so the page
  /// still needs no scrolling from 900×650 on.
  bool get _low => _narrow && _window.height < AppPageSizes.playLowBelowHeight;

  double get _contentWidth =>
      math.min(_window.width - 2 * AppPageSizes.sideDesktop, 1680);

  double get _sideWidth => _contentWidth < AppPageSizes.playSide * 3
      ? AppPageSizes.playSideNarrow
      : AppPageSizes.playSide;

  Future<void> _start() async {
    final id = await _ctrl.start();
    if (id != null && mounted) context.go(AppRoutes.game(id));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(playSetupControllerProvider);
    if (s.count case PoolCountReady(:final count)) _lastCount = count;
    final l = _l;
    if (isPhonePage(context)) {
      final strip = _window.height >= AppSizes.mobileLandscapeMaxHeight;
      return FilmPage(
        current: FilmNav.play,
        holes: !strip,
        color: AppColors.surface,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // With fewer questions the strip takes the height they leave.
            if (strip)
              s.availability.hidesAny
                  ? const Expanded(child: FilmPhotoStrip(grow: true))
                  : const FilmPhotoStrip(),
            PageFrame(
              vertical: AppSpacing.s16,
              child: _choices(l, s, phone: true, photosLink: strip),
            ),
          ],
        ),
        bottom: _phoneBar(l, s),
      );
    }
    return FilmPage(
      current: FilmNav.play,
      body: PageFrame(
        top: _low ? AppSpacing.s8 : AppSpacing.s18,
        bottom: _low ? AppSpacing.s8 : AppSpacing.s22,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: _low ? AppSpacing.s10 : AppSpacing.s22,
                    horizontal: AppSpacing.s26,
                  ),
                  child: _choices(l, s, phone: false),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s18),
            SizedBox(width: _sideWidth, child: _side(l, s)),
          ],
        ),
      ),
    );
  }

  // ---- choices ----------------------------------------------------------------

  Widget _choices(
    AppLocalizations l,
    PlaySetupState s, {
    required bool phone,
    bool photosLink = false,
  }) {
    final title = _title(l, phone: phone);
    if (s.loadError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: AppSpacing.s20),
          Text(
            l.playOptionsError,
            style: AppPageText.body(18, color: AppColors.danger),
          ),
          const SizedBox(height: AppSpacing.s14),
          AppButton(
            label: l.playRetry,
            variant: AppButtonVariant.outlined,
            size: AppButtonSize.page,
            height: AppPageSizes.buttonOutlineHeight,
            fontSize: AppPageSizes.buttonOutlineText,
            onPressed: _ctrl.reload,
          ),
        ],
      );
    }
    final narrow = !phone && _narrow;
    final low = !phone && _low;
    final options = s.options;
    final setup = s.setup;
    final rowHeight = low
        ? AppSizes.minTouchTarget
        : phone || narrow
        ? AppPageSizes.tileMinHeightRow
        : AppPageSizes.tileMinHeight;
    final wideText = low
        ? AppPageSizes.tileTextSmall
        : narrow
        ? AppPageSizes.tileTextPhone
        : _window.height >= AppPageSizes.playTallFrom
        ? AppPageSizes.tileTextTall
        : AppPageSizes.tileText;
    final small = phone ? AppPageSizes.tileTextSmall : wideText;

    List<Widget> skeletons(int count) => [
      for (var i = 0; i < count; i++)
        SizedBox(
          height: rowHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: const SkeletonBox(),
          ),
        ),
    ];

    final allEras = OptionTile(
      label: l.playEraAll,
      selected: setup.allEras,
      multi: true,
      minHeight: phone ? AppPageSizes.tileMinHeightRow : rowHeight,
      fontSize: phone ? AppPageSizes.tileTextPhone : wideText,
      onTap: _ctrl.selectAllEras,
    );
    final eraTiles = [
      if (options != null)
        for (final id in options.eraIds)
          OptionTile(
            label: l.eraName(id),
            subLabel: l.eraRange(id),
            selected: setup.eraIds.contains(id),
            multi: true,
            minHeight: phone ? AppPageSizes.tileMinHeightPhone : rowHeight,
            fontSize: phone ? AppPageSizes.tileTextPhone : wideText,
            onTap: () => _ctrl.toggleEra(id),
          ),
    ];
    final eraCount = eraTiles.length;
    // Phone: "all eras" has its own row, or completes an odd number.
    final allBeside = phone && eraCount.isOdd;
    final eraColumns = phone
        ? 2
        : options == null
        ? (narrow ? 4 : 7)
        : evenColumns(eraCount + 1, narrow ? 4 : 7);
    final askEra = options == null || eraCount > 0;
    final kinds = s.ready ? s.availability.kinds() : PlayKind.values;
    final askKind = kinds.isNotEmpty;
    final eras = _Question(
      title: l.playEraTitle,
      hint: l.playEraHint,
      phone: phone,
      low: low,
      child: OptionGrid(
        semanticLabel: l.playEraTitle,
        fill: !phone,
        columns: eraColumns,
        leading: phone && options != null && !allBeside ? allEras : null,
        children: options == null
            ? skeletons(phone ? 6 : 7)
            : [if (!phone || allBeside) allEras, ...eraTiles],
      ),
    );
    final regions = _Question(
      title: l.playRegionTitle,
      hint: l.playRegionHint,
      phone: phone,
      low: low,
      child: OptionGrid(
        semanticLabel: l.playRegionTitle,
        fill: !phone,
        columns: phone && _window.width < AppPageSizes.playSmallPhone
            ? 3
            : phone || narrow
            ? 4
            : 8,
        children: options == null
            ? skeletons(8)
            : [
                for (final id in <String?>[null, ...options.regionIds])
                  OptionTile(
                    label: l.regionName(id),
                    selected: setup.regionId == id,
                    minHeight: rowHeight,
                    fontSize: small,
                    onTap: () => _ctrl.selectRegion(id),
                  ),
              ],
      ),
    );
    final kindTiles = [
      for (final k in kinds)
        OptionTile(
          label: l.kindName(k),
          selected: setup.kind == k,
          minHeight: rowHeight,
          fontSize: small,
          onTap: () => _ctrl.selectKind(k),
        ),
    ];
    final timeTiles = [
      for (final t in PlayTime.values)
        OptionTile(
          label: l.timeName(t),
          selected: setup.time == t,
          minHeight: rowHeight,
          fontSize: small,
          onTap: () => _ctrl.selectTime(t),
        ),
    ];
    // Wide windows show both questions on one line.
    final oneLine = !phone && !narrow;
    final kind = _Question(
      title: l.playKindTitle,
      phone: phone,
      low: low,
      child: OptionGrid(
        semanticLabel: l.playKindTitle,
        fill: !phone,
        columns: 3,
        beside: oneLine ? timeTiles : const [],
        children: !s.ready ? skeletons(3) : kindTiles,
      ),
    );
    final time = _Question(
      title: l.playTimeTitle,
      phone: phone,
      low: low,
      child: OptionGrid(
        semanticLabel: l.playTimeTitle,
        fill: !phone,
        columns: 4,
        beside: oneLine && askKind ? kindTiles : const [],
        children: !s.ready ? skeletons(4) : timeTiles,
      ),
    );

    if (phone) {
      const gap = SizedBox(height: AppSpacing.s16);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          if (askEra) ...[gap, eras],
          gap,
          regions,
          if (askKind) ...[gap, kind],
          gap,
          time,
          if (photosLink)
            Center(
              child: TextLink(
                key: const ValueKey('photos-link'),
                label: l.playPhotosLink,
                semanticLabel: '${l.playPhotosLink}, ${l.legalOpensInNewTab}',
                onTap: () => openLegalPage(ref, LegalPage.photos),
              ),
            ),
        ],
      );
    }
    final gap = SizedBox(
      height: low
          ? AppSpacing.s6
          : narrow
          ? AppSpacing.s10
          : AppSpacing.s20,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        if (askEra) ...[
          gap,
          Expanded(
            flex: questionFlex(
              narrow && (options == null || eraCount + 1 > eraColumns) ? 2 : 1,
            ),
            child: eras,
          ),
        ],
        gap,
        Expanded(flex: questionFlex(narrow ? 2 : 1), child: regions),
        gap,
        if (narrow) ...[
          if (askKind) ...[Expanded(flex: questionFlex(1), child: kind), gap],
          Expanded(flex: questionFlex(1), child: time),
        ] else
          Expanded(
            flex: questionFlex(1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (askKind) ...[
                  Expanded(child: kind),
                  const SizedBox(width: AppSpacing.s26),
                ],
                Expanded(child: time),
              ],
            ),
          ),
      ],
    );
  }

  Widget _title(AppLocalizations l, {required bool phone}) {
    return _Baseline(
      gap: phone ? AppSpacing.s8 : AppSpacing.s18,
      spread: phone,
      first: Semantics(
        header: true,
        child: Text(
          l.playTitle,
          style: AppPageText.display(phone || _low ? 34 : 46),
        ),
      ),
      second: Text(
        l.playSubtitle(formatScore(PlaySetupScreen.maxScore, _lang)),
        style: AppPageText.body(
          phone ? AppPageSizes.tileSub : 16,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  // ---- count and start ---------------------------------------------------------

  bool _starting(PlaySetupState s) => s.busy == PlayBusy.free;

  Widget _board(PlaySetupState s, double height) {
    final known = _lastCount;
    final fresh = s.count is PoolCountReady;
    return Opacity(
      opacity: fresh ? 1 : AppOpacity.disabled,
      child: FlapBoard(
        key: const ValueKey('pool-flaps'),
        text: known == null || s.count is PoolCountFailed
            ? ''
            : formatScore(known, _lang),
        semanticLabel: '',
        height: height,
        minSlots: 2,
        expand: true,
      ),
    );
  }

  /// The count as one announced sentence; the leaves and the caption are only
  /// drawn.
  Widget _announced(AppLocalizations l, PlaySetupState s, Widget child) =>
      Semantics(
        container: true,
        liveRegion: true,
        excludeSemantics: true,
        label: switch (s.count) {
          PoolCountLoading() => l.playPoolLoading,
          PoolCountReady(:final count, :final enough) =>
            '${l.playPoolCount(formatScore(count, _lang))}'
                '${enough ? '' : ' ${l.playPoolNotEnough}'}',
          PoolCountFailed() => l.playPoolError,
        },
        child: child,
      );

  /// Why the start button is off, or why the last start failed.
  String? _problem(AppLocalizations l, PlaySetupState s) => switch (s.count) {
    PoolCountReady(enough: false) => l.playPoolNotEnough,
    PoolCountFailed() => l.playPoolError,
    _ => s.actionError == null ? null : l.messageFor(s.actionError!),
  };

  Widget _problemText(String text) => Text(
    text,
    key: const ValueKey('play-problem'),
    style: AppPageText.body(
      16,
      weight: FontWeight.w600,
      color: AppColors.accent,
    ),
  );

  Widget _startButton(
    AppLocalizations l,
    PlaySetupState s,
    double height,
    double fontSize,
  ) => AppButton(
    label: _starting(s) ? l.playStarting : l.playStart,
    size: AppButtonSize.page,
    height: height,
    fontSize: fontSize,
    fullWidth: true,
    onDarkDisabled: true,
    onPressed: s.canStart ? _start : null,
  );

  Widget _side(AppLocalizations l, PlaySetupState s) {
    final setup = s.setup;
    final problem = _problem(l, s);
    final flap = (_window.height - AppPageSizes.playSideRest)
        .clamp(AppPageSizes.playFlapMin, AppPageSizes.playFlap)
        .toDouble();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.dock,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: FocusRingGround(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.playSummaryTitle,
                style: AppPageText.display(27, color: AppColors.onDock),
              ),
              const SizedBox(height: AppSpacing.s16),
              _announced(
                l,
                s,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _board(s, flap),
                    const SizedBox(height: AppSpacing.s10),
                    Text(
                      l.playPoolCaption,
                      style: AppPageText.display(
                        30,
                        color: AppColors.roundDone,
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s18),
              _row(l.playRowEra, l.eraSummary(setup.eraIds)),
              _row(l.playRowRegion, l.regionName(setup.regionId)),
              if (s.availability.kinds().isNotEmpty)
                _row(l.playRowKind, l.kindName(setup.kind)),
              _row(l.playRowTime, l.timeName(setup.time)),
              const SizedBox(height: AppSpacing.s14),
              const Spacer(),
              if (problem != null) ...[
                _problemText(problem),
                const SizedBox(height: AppSpacing.s12),
              ],
              _startButton(l, s, AppPageSizes.playStart, 36),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.dockRaised)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppPageText.body(17, color: AppColors.roundDone)),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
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

  /// Phone: the count and the start button, always in reach.
  Widget _phoneBar(AppLocalizations l, PlaySetupState s) {
    final problem = _problem(l, s);
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      key: const ValueKey('play-bar'),
      color: AppColors.dock,
      child: FocusRingGround(
        child: PageFrame(
          top: AppSpacing.s12,
          bottom: math.max(AppSpacing.s18, pad.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (problem != null) ...[
                _problemText(problem),
                const SizedBox(height: AppSpacing.s10),
              ],
              Row(
                children: [
                  _announced(
                    l,
                    s,
                    SizedBox(
                      width: AppPageSizes.playBarCount,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _board(s, AppPageSizes.playFlapPhone),
                          const SizedBox(height: AppSpacing.s4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l.playPoolCaption,
                              style: AppPageText.display(
                                18,
                                color: AppColors.roundDone,
                                height: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s14),
                  Expanded(
                    child: _startButton(l, s, AppPageSizes.playStartPhone, 30),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A heading with a remark beside it on the same baseline.
class _Baseline extends StatelessWidget {
  const _Baseline({
    required this.first,
    required this.second,
    required this.gap,
    this.spread = false,
  });

  final Widget first;
  final Widget second;
  final double gap;

  /// The remark stands at the far end.
  final bool spread;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: spread ? WrapAlignment.spaceBetween : WrapAlignment.start,
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: gap,
    children: [first, second],
  );
}

/// One question of the setup: heading, remark, tiles.
class _Question extends StatelessWidget {
  const _Question({
    required this.title,
    required this.child,
    required this.phone,
    this.low = false,
    this.hint,
  });

  final String title;
  final String? hint;
  final Widget child;
  final bool phone;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final head = _Baseline(
      gap: AppSpacing.s14,
      first: Text(
        title,
        style: AppPageText.display(low ? 22 : (phone ? 25 : 27)),
      ),
      second: hint == null
          ? const SizedBox.shrink()
          : Text(
              hint!,
              style: AppPageText.body(
                phone || low ? 14 : 16,
                color: AppColors.textSecondary,
              ),
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        SizedBox(height: low ? AppSpacing.s4 : AppSpacing.s8),
        if (phone) child else Expanded(child: child),
      ],
    );
  }
}
