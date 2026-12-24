import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/card_density.dart';
import 'app_card.dart';
import 'hint_columns.dart';

/// Text block on the photo's dark fade in the round result (A5.4): the
/// "CORRECT ANSWER" eyebrow, the answer title with its year (range) and an
/// optional source / license line. Put it in `PhotoFrame.caption` (which draws
/// the fade and the 48/20/18 padding).
class AnswerCaption extends StatelessWidget {
  const AnswerCaption({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.yearText,
    this.sourceLine,
    this.reservedRight = 0,
    this.trailing,
  });

  /// Already upper-cased in the l10n text (Turkish "İ"/"I" rules).
  final String eyebrow;

  /// Answer title; may be empty (then only the year is shown).
  final String title;
  final String yearText;

  /// "Kaynak: …"; null = no line.
  final String? sourceLine;

  /// Space kept free on the right (the photo's zoom buttons sit there).
  final double reservedRight;

  /// A11.2: an action at the bottom right of the caption (the "Story" button
  /// when the story card does not fit under the photo). Null = the caption
  /// is text only, exactly as before.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = _text();
    final action = trailing;
    if (action == null) return text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: text),
        const SizedBox(width: AppSpacing.s12),
        action,
      ],
    );
  }

  Widget _text() {
    final headline = title.isEmpty ? yearText : '$title · $yearText';
    return IgnorePointer(
      child: Padding(
        padding: EdgeInsets.only(right: reservedRight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eyebrow,
              style: AppTextStyles.overline.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: AppSpacing.s4),
            Text(
              headline,
              key: const ValueKey('answer-headline'),
              style: AppTextStyles.title1.copyWith(color: AppColors.onDock),
            ),
            if (sourceLine != null) ...[
              const SizedBox(height: AppSpacing.s4),
              Text(
                sourceLine!,
                key: const ValueKey('answer-source'),
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.onDockMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One hint of [ResultHintsCard].
class ResultHint {
  const ResultHint({required this.title, required this.body});

  final String title;
  final String body;
}

/// "Hints for this photo" card of the round result: a grid of small hint
/// cards (3 columns, 1 on a narrow width).
class ResultHintsCard extends StatelessWidget {
  const ResultHintsCard({
    super.key,
    required this.title,
    required this.hints,
    this.density = CardDensity.normal,
  });

  final String title;
  final List<ResultHint> hints;

  /// Short windows (A5.4): from tight on the hints always sit in one row of
  /// three, with less padding and bodies cut at two lines, so the card has a
  /// fixed, small height. Bodies are cut at three lines (two when tight) so
  /// the photo's room for the card is known.
  final CardDensity density;

  static const double _gap = 10;

  static double _textHeight(
    BuildContext context,
    String text,
    TextStyle style,
    double width, {
    int? maxLines,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
    )..layout(maxWidth: width < 1 ? 1 : width);
    final h = painter.height;
    painter.dispose();
    return h;
  }

  /// Height of the card at [width] (TextPainter, same styles, paddings and
  /// line limits as the widget), so the photo can give way to it.
  static double measureHeight(
    BuildContext context, {
    required String title,
    required List<ResultHint> hints,
    required double width,
    required CardDensity density,
  }) {
    if (hints.isEmpty) return 0;
    final tight = density.isTight;
    final vPad = tight ? AppSpacing.s12 : AppSpacing.s18;
    final hPad = tight ? density.cardPadding : AppSpacing.s20;
    final itemPad = tight ? AppSpacing.s10 : AppSpacing.s12;
    final inner = width - 2 * (hPad + AppSizes.borderWidth);
    final columns = hintColumns(inner, hints.length);
    final itemWidth = (inner - _gap * (columns - 1)) / columns;
    final textWidth = itemWidth - 2 * (itemPad + AppSizes.borderWidth);

    double itemHeight(ResultHint h) =>
        2 * (itemPad + AppSizes.borderWidth) +
        _textHeight(
          context,
          h.title,
          AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.w600),
          textWidth,
          maxLines: 1,
        ) +
        AppSpacing.s4 +
        _textHeight(
          context,
          h.body,
          AppTextStyles.caption,
          textWidth,
          maxLines: tight ? 2 : 3,
        );

    var rows = 0.0;
    var rowCount = 0;
    for (var i = 0; i < hints.length; i += columns) {
      var tallest = 0.0;
      for (var k = i; k < i + columns && k < hints.length; k++) {
        final t = itemHeight(hints[k]);
        if (t > tallest) tallest = t;
      }
      rows += tallest;
      rowCount++;
    }
    final head = _textHeight(
      context,
      title,
      AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
      inner,
    );
    return 2 * (vPad + AppSizes.borderWidth) +
        head +
        (tight ? AppSpacing.s8 : AppSpacing.s12) +
        rows +
        _gap * (rowCount - 1);
  }

  @override
  Widget build(BuildContext context) {
    final tight = density.isTight;
    return AppCard(
      padding: tight
          ? EdgeInsets.symmetric(
              vertical: AppSpacing.s12,
              horizontal: density.cardPadding,
            )
          : const EdgeInsets.symmetric(
              vertical: AppSpacing.s18,
              horizontal: AppSpacing.s20,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(height: tight ? AppSpacing.s8 : AppSpacing.s12),
          LayoutBuilder(
            builder: (context, box) {
              final columns = hintColumns(box.maxWidth, hints.length);
              final itemWidth = (box.maxWidth - _gap * (columns - 1)) / columns;
              return Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (var i = 0; i < hints.length; i++)
                    SizedBox(
                      width: itemWidth,
                      child: _HintItem(
                        key: ValueKey('result-hint-${i + 1}'),
                        hint: hints[i],
                        tight: tight,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HintItem extends StatelessWidget {
  const _HintItem({super.key, required this.hint, this.tight = false});

  final ResultHint hint;
  final bool tight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(tight ? AppSpacing.s10 : AppSpacing.s12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          width: AppSizes.borderWidth,
          color: AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hint.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodySmall.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            hint.body,
            maxLines: tight ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
