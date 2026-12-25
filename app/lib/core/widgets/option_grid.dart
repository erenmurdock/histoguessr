import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_page_theme.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import 'interactive_surface.dart';
import 'whole_word_fit.dart';

/// One choice of an [OptionGrid]: white with a thin edge; selected = yellow
/// with a dark edge. Fills the cell it is given. The label wraps at spaces
/// only; in an [OptionGrid] the labels of a row shrink together for that.
class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.subLabel,
    this.multi = false,
    this.fontSize = AppPageSizes.tileText,
    this.minHeight = AppPageSizes.tileMinHeight,
  });

  final String label;
  final String? subLabel;
  final bool selected;
  final VoidCallback? onTap;

  /// Multi-select: announced as a toggle; otherwise a radio button.
  final bool multi;
  final double fontSize;
  final double minHeight;

  TextStyle get _labelStyle => AppPageText.body(
    fontSize,
    weight: FontWeight.w600,
    height: 1.15,
    color: selected ? AppColors.onAccent : AppColors.textPrimary,
  );

  /// What the label needs: its longest word, and how far it may shrink.
  WordFit _fit(BuildContext context, {double ratio = 1, double gap = 0}) =>
      WordFit(
        wordWidth: longestWordWidth(context, label, _labelStyle),
        minScale: math.min(1, AppPageSizes.tileTextMin / fontSize),
        ratio: ratio,
        inset: gap + 2 * (AppSpacing.s4 + AppPageSizes.outlineWidth),
      );

  @override
  Widget build(BuildContext context) {
    final sub = subLabel;
    // The minimum stands outside the surface: the row measures its cells by
    // it, the tile then fills the row.
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: InteractiveSurface(
        semanticLabel: sub == null ? label : '$label $sub',
        onTap: onTap,
        role: multi ? SurfaceRole.button : SurfaceRole.radio,
        selected: multi ? null : selected,
        toggled: multi ? selected : null,
        radius: AppRadius.button,
        builder: (context, hovered) => Container(
          width: double.infinity,
          height: double.infinity,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent
                : hovered
                ? AppColors.surfaceRaised
                : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              width: AppPageSizes.outlineWidth,
              color: selected
                  ? AppColors.onAccent
                  : hovered
                  ? AppColors.fieldBorder
                  : AppColors.tileBorder,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              WholeWordFit(
                fits: _RowFits.of(context) ?? [_fit(context)],
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _labelStyle,
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppPageText.body(
                    AppPageSizes.tileSub,
                    height: 1.2,
                    color: selected
                        ? AppColors.onAccent
                        : AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The label needs of every tile in one grid row.
class _RowFits extends InheritedWidget {
  const _RowFits({required this.fits, required super.child});

  final List<WordFit> fits;

  static List<WordFit>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RowFits>()?.fits;

  @override
  bool updateShouldNotify(_RowFits old) => !listEquals(fits, old.fits);
}

/// Equal-width grid that always fills its rows: a short last row shares the
/// width among its own tiles, so no half row is left. With [fill] the rows
/// also share the height they are given.
class OptionGrid extends StatelessWidget {
  const OptionGrid({
    super.key,
    required this.columns,
    required this.children,
    this.fill = false,
    this.leading,
    this.gap = AppPageSizes.tileGap,
    this.semanticLabel,
    this.beside = const [],
  });

  final int columns;

  /// The tiles of an equally wide, one-row grid on the same line: their
  /// labels and ours keep one size.
  final List<Widget> beside;
  final List<Widget> children;
  final bool fill;

  /// A full-width first row (phone: "All eras").
  final Widget? leading;
  final double gap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final rows = <List<Widget>>[
      if (leading != null) [leading!],
      for (var i = 0; i < children.length; i += columns)
        children.sublist(
          i,
          i + columns > children.length ? children.length : i + columns,
        ),
    ];
    Widget row(List<Widget> cells) => _RowFits(
      fits: [
        for (final cell in cells)
          if (cell is OptionTile) cell._fit(context, gap: gap),
        for (final cell in beside)
          if (cell is OptionTile)
            cell._fit(context, ratio: cells.length / beside.length, gap: gap),
      ],
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(child: cells[i]),
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            fill
                ? Expanded(child: row(rows[i]))
                : IntrinsicHeight(child: row(rows[i])),
          ],
        ],
      ),
    );
  }
}
