import 'package:flutter/material.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/hint_card_tile.dart';
import '../../core/widgets/hint_columns.dart';

/// One revealed hint, already in the screen language.
class HintLine {
  const HintLine({
    required this.number,
    required this.title,
    required this.body,
    required this.semanticLabel,
  });

  final int number;
  final String title;
  final String body;
  final String semanticLabel;
}

/// The revealed hints under the photo while guessing (A5.4 follow-up): the
/// title and the full hint cards (no text is cut), as wide as the photo. The
/// grid has three, two or one column by its width ([hintColumns]). Its height
/// is part of the left column: the photo gives way to it (see
/// [HintsBlockMeasure]); only when even the smallest photo leaves too little
/// room the block scrolls inside itself (never the page).
class GuessHintsBlock extends StatelessWidget {
  const GuessHintsBlock({
    super.key,
    required this.title,
    required this.hints,
    this.maxHeight = double.infinity,
  });

  final String title;
  final List<HintLine> hints;

  /// Height limit; longer content scrolls inside the block.
  final double maxHeight;

  static const double gap = hintGridGap;

  @override
  Widget build(BuildContext context) {
    Widget tile(HintLine h) => HintCardTile(
      key: ValueKey('hint-${h.number}'),
      number: h.number,
      title: h.title,
      body: h.body,
      semanticLabel: h.semanticLabel,
    );

    final content = LayoutBuilder(
      builder: (context, box) {
        final columns = hintColumns(box.maxWidth, hints.length);
        final rows = <Widget>[];
        for (var i = 0; i < hints.length; i += columns) {
          final slice = hints.sublist(
            i,
            i + columns < hints.length ? i + columns : hints.length,
          );
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var k = 0; k < columns; k++) ...[
                    if (k > 0) const SizedBox(width: gap),
                    Expanded(
                      child: k < slice.length
                          ? tile(slice[k])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
          rows.add(const SizedBox(height: gap));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppTextStyles.title3),
            ),
            const SizedBox(height: gap),
            ...rows,
          ],
        );
      },
    );

    if (maxHeight.isInfinite) return content;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        key: const ValueKey('hints-scroll'),
        child: content,
      ),
    );
  }
}

/// Natural height of a [GuessHintsBlock] for a given width, measured with
/// TextPainter (same styles and paddings as [HintCardTile]), so the photo can
/// be sized before the block is laid out.
abstract final class HintsBlockMeasure {
  // HintCardTile: inset AppCard (padding 12 + border 1 per side), a 24 px
  // badge and a 12 px gap before the text column.
  static const double _tilePad = AppSpacing.s12 + 1;
  static const double _badge = 24;

  static double _textHeight(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    // A Text widget merges its style into the inherited default (line height
    // included); measure the same way.
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(text: text, style: effective),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width < 1 ? 1 : width);
    final h = painter.height;
    painter.dispose();
    return h;
  }

  static double _tileHeight(
    BuildContext context,
    HintLine h,
    double tileWidth,
  ) {
    final textWidth = tileWidth - 2 * _tilePad - _badge - AppSpacing.s12;
    final titleH = _textHeight(
      context,
      h.title,
      AppTextStyles.label,
      textWidth,
    );
    final bodyH = _textHeight(
      context,
      h.body,
      AppTextStyles.caption,
      textWidth,
    );
    final content = titleH + AppSpacing.s4 + bodyH;
    return 2 * _tilePad + (content > _badge ? content : _badge);
  }

  /// Height of the whole block (title included) at [width].
  static double height({
    required BuildContext context,
    required String title,
    required List<HintLine> hints,
    required double width,
  }) {
    if (hints.isEmpty) return 0;
    const gap = GuessHintsBlock.gap;
    final header =
        _textHeight(context, title, AppTextStyles.title3, width) + gap;
    final columns = hintColumns(width, hints.length);
    final tileWidth = (width - gap * (columns - 1)) / columns;
    var total = header;
    for (var i = 0; i < hints.length; i += columns) {
      var tallest = 0.0;
      for (var k = i; k < i + columns && k < hints.length; k++) {
        final t = _tileHeight(context, hints[k], tileWidth);
        if (t > tallest) tallest = t;
      }
      total += tallest + gap;
    }
    return total;
  }
}
