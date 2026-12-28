import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/game_models.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_page_theme.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_room_theme.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/film_header.dart';
import '../../core/widgets/option_grid.dart';
import '../../core/widgets/select_button.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/play_setup_l10n.dart';
import '../../l10n/room_l10n.dart';
import '../play_setup/play_setup_controller.dart';
import '../play_setup/play_setup_state.dart';
import '../play_setup/pool_count_provider.dart';
import 'room_setup.dart';

/// The four questions of a room, on its entry page and in the lobby's
/// settings window. Controlled: [onChanged] gets every new choice.
///
/// Wide: era, region, then time and photo type side by side; with [fill] the
/// rows share the height. Phone: time and type as tiles, region and era as
/// buttons that open their choices.
class RoomOptions extends ConsumerWidget {
  const RoomOptions({
    super.key,
    required this.setup,
    required this.onChanged,
    required this.width,
    this.fill = false,
  });

  final RoomSetup setup;
  final ValueChanged<RoomSetup> onChanged;

  /// Room the questions have.
  final double width;
  final bool fill;

  PlaySetup get _play => setup.play;

  void _set(PlaySetup play) => onChanged(setup.withPlay(play));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final read = ref.watch(filterOptionsProvider);
    if (read.hasError && !read.isLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
            onPressed: () => ref.invalidate(filterOptionsProvider),
          ),
        ],
      );
    }
    final options = read.value;
    return isPhonePage(context)
        ? _phone(context, l, options)
        : _wide(context, l, options);
  }

  // ---- wide -----------------------------------------------------------------

  Widget _wide(BuildContext context, AppLocalizations l, FilterOptions? o) {
    final narrow = width < AppPageSizes.playNarrowCard;
    final row = narrow ? AppSizes.minTouchTarget : AppPageSizes.tileMinHeight;
    final text = narrow
        ? AppPageSizes.tileTextSmall
        : MediaQuery.sizeOf(context).height >= AppPageSizes.playTallFrom
        ? AppPageSizes.tileTextTall
        : AppRoomSizes.tileText;
    final times = _times(l, row, text);
    final kinds = _kinds(l, row, text);
    final eras = _Question(
      title: l.playEraTitle,
      hint: l.playEraHint,
      fill: fill,
      child: OptionGrid(
        semanticLabel: l.playEraTitle,
        fill: fill,
        columns: narrow ? 4 : 7,
        children: o == null
            ? _skeletons(7, row)
            : [
                _allEras(l, row, text),
                for (final id in o.eraIds) _era(l, id, o, row, text),
              ],
      ),
    );
    final regions = _Question(
      title: l.playRegionTitle,
      hint: l.playRegionHint,
      fill: fill,
      child: OptionGrid(
        semanticLabel: l.playRegionTitle,
        fill: fill,
        columns: narrow ? 4 : 8,
        children: o == null
            ? _skeletons(8, row)
            : [
                for (final id in <String?>[null, ...o.regionIds])
                  _region(
                    l,
                    id,
                    row,
                    text,
                    () => _set(_play.copyWith(regionId: id)),
                  ),
              ],
      ),
    );
    final last = Row(
      crossAxisAlignment: fill
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _Question(
            title: l.playTimeTitle,
            fill: fill,
            child: OptionGrid(
              semanticLabel: l.playTimeTitle,
              fill: fill,
              columns: 3,
              beside: kinds,
              children: times,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s26),
        Expanded(
          child: _Question(
            title: l.playKindTitle,
            fill: fill,
            child: OptionGrid(
              semanticLabel: l.playKindTitle,
              fill: fill,
              columns: 3,
              beside: times,
              children: kinds,
            ),
          ),
        ),
      ],
    );
    const gap = SizedBox(height: AppSpacing.s12);
    // Two rows of tiles weigh about twice as much as one.
    Widget part(Widget child, {bool twoRows = false}) =>
        fill ? Expanded(flex: twoRows ? 5 : 3, child: child) : child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        part(eras, twoRows: narrow),
        gap,
        part(regions, twoRows: narrow),
        gap,
        part(last),
      ],
    );
  }

  // ---- phone ----------------------------------------------------------------

  Widget _phone(BuildContext context, AppLocalizations l, FilterOptions? o) {
    const row = AppRoomSizes.tilePhone;
    const text = AppRoomSizes.tileTextPhone;
    const gap = SizedBox(height: AppSpacing.s12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Question(
          title: l.playTimeTitle,
          phone: true,
          child: OptionGrid(
            semanticLabel: l.playTimeTitle,
            columns: 3,
            children: _times(l, row, text),
          ),
        ),
        gap,
        _Question(
          title: l.playKindTitle,
          phone: true,
          child: OptionGrid(
            semanticLabel: l.playKindTitle,
            columns: 3,
            children: _kinds(l, row, text, short: true),
          ),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: SelectButton(
                key: const ValueKey('room-region'),
                label: l.playRegionTitle,
                value: l.regionName(_play.regionId),
                onTap: o == null ? null : () => _openRegions(context, o),
              ),
            ),
            const SizedBox(width: AppPageSizes.tileGap),
            Expanded(
              child: SelectButton(
                key: const ValueKey('room-era'),
                label: l.playEraTitle,
                value: l.eraSummary(_play.eraIds),
                onTap: o == null ? null : () => _openEras(context, o),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _openRegions(BuildContext context, FilterOptions o) =>
      _openSheet(
        context,
        (l, close) => _Sheet(
          title: l.playRegionTitle,
          hint: l.playRegionHint,
          tiles: [
            for (final id in <String?>[null, ...o.regionIds])
              _region(
                l,
                id,
                AppRoomSizes.tilePhone,
                AppRoomSizes.tileTextPhone,
                () {
                  _set(_play.copyWith(regionId: id));
                  close();
                },
              ),
          ],
        ),
      );

  Future<void> _openEras(BuildContext context, FilterOptions o) {
    var current = this;
    return _openSheet(
      context,
      (l, close) => StatefulBuilder(
        builder: (context, setState) {
          // The page below changes along; the sheet keeps its own copy.
          final sheet = RoomOptions(
            setup: current.setup,
            width: width,
            onChanged: (next) {
              onChanged(next);
              setState(
                () => current = RoomOptions(
                  setup: next,
                  onChanged: onChanged,
                  width: width,
                ),
              );
            },
          );
          const row = AppRoomSizes.tilePhone;
          const text = AppRoomSizes.tileTextPhone;
          return _Sheet(
            title: l.playEraTitle,
            hint: l.playEraHint,
            leading: sheet._allEras(l, row, text),
            tiles: [for (final id in o.eraIds) sheet._era(l, id, o, row, text)],
            closeLabel: l.roomClose,
            onClose: close,
          );
        },
      ),
    );
  }

  static Future<void> _openSheet(
    BuildContext context,
    Widget Function(AppLocalizations l, VoidCallback close) build,
  ) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (context) =>
        build(AppLocalizations.of(context), () => Navigator.of(context).pop()),
  );

  // ---- tiles ----------------------------------------------------------------

  static List<Widget> _skeletons(int count, double height) => [
    for (var i = 0; i < count; i++)
      SizedBox(
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.button),
          child: const SkeletonBox(),
        ),
      ),
  ];

  OptionTile _allEras(AppLocalizations l, double height, double text) =>
      OptionTile(
        label: l.playEraAll,
        selected: _play.allEras,
        multi: true,
        minHeight: height,
        fontSize: text,
        onTap: () => _set(_play.clearEras()),
      );

  OptionTile _era(
    AppLocalizations l,
    String id,
    FilterOptions o,
    double height,
    double text,
  ) => OptionTile(
    label: l.eraName(id),
    subLabel: l.eraRange(id),
    selected: _play.eraIds.contains(id),
    multi: true,
    minHeight: height,
    fontSize: text,
    onTap: () => _set(_play.toggleEra(id, o.eraIds)),
  );

  OptionTile _region(
    AppLocalizations l,
    String? id,
    double height,
    double text,
    VoidCallback onTap,
  ) => OptionTile(
    label: l.regionName(id),
    selected: _play.regionId == id,
    minHeight: height,
    fontSize: text,
    onTap: onTap,
  );

  List<Widget> _times(AppLocalizations l, double height, double text) => [
    for (final s in roomRoundTimes)
      OptionTile(
        label: l.roomTime(s),
        selected: setup.seconds == s,
        minHeight: height,
        fontSize: text,
        onTap: () => onChanged(setup.withSeconds(s)),
      ),
  ];

  List<Widget> _kinds(
    AppLocalizations l,
    double height,
    double text, {
    bool short = false,
  }) => [
    for (final k in PlayKind.values)
      OptionTile(
        label: short && k == PlayKind.ai ? l.roomKindAiShort : l.kindName(k),
        selected: _play.kind == k,
        minHeight: height,
        fontSize: text,
        onTap: () => _set(_play.copyWith(kind: k)),
      ),
  ];
}

/// True when the server said that [setup] has too few photos for a game.
/// Unknown (loading, failed) is not "too few".
bool watchFewPhotos(WidgetRef ref, RoomSetup setup) =>
    ref.watch(poolCountProvider(poolKey(setup.toSettings()))).value?.enough ==
    false;

class _Question extends StatelessWidget {
  const _Question({
    required this.title,
    required this.child,
    this.hint,
    this.fill = false,
    this.phone = false,
  });

  final String title;
  final String? hint;
  final Widget child;
  final bool fill;
  final bool phone;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: AppSpacing.s10,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          Text(title, style: AppPageText.display(phone ? 23 : 27, height: 1)),
          if (hint case final h?)
            Text(
              h,
              style: AppPageText.body(
                16,
                height: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.s8),
      if (fill) Expanded(child: child) else child,
    ],
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.hint,
    required this.tiles,
    this.leading,
    this.closeLabel,
    this.onClose,
  });

  final String title;
  final String hint;
  final List<Widget> tiles;
  final Widget? leading;
  final String? closeLabel;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppPageSizes.sidePhone + pad.left,
        AppSpacing.s18,
        AppPageSizes.sidePhone + pad.right,
        math.max(AppSpacing.s18, pad.bottom),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppPageText.display(28)),
          ),
          Text(
            hint,
            style: AppPageText.body(16, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.s12),
          OptionGrid(
            semanticLabel: title,
            columns: 2,
            leading: leading,
            children: tiles,
          ),
          if (onClose != null) ...[
            const SizedBox(height: AppSpacing.s14),
            AppButton(
              key: const ValueKey('sheet-close'),
              label: closeLabel!,
              size: AppButtonSize.page,
              height: AppRoomSizes.enterPhone,
              fontSize: AppPageSizes.buttonNavyText,
              variant: AppButtonVariant.outlined,
              fullWidth: true,
              onPressed: onClose,
            ),
          ],
        ],
      ),
    );
  }
}
