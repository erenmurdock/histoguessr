import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import '../theme/card_density.dart';
import 'app_button.dart';
import 'app_card.dart';
import 'interactive_surface.dart';

/// Texts of [StoryCard] and its dialog (from l10n, see
/// `AppLocalizations.storyLabels`).
class StoryLabels {
  const StoryLabels({
    required this.title,
    required this.readMore,
    required this.close,
    required this.source,
    required this.newTab,
  });

  /// "Hikâye" / "Story".
  final String title;
  final String readMore;
  final String close;

  /// "Kaynak" / "Source".
  final String source;

  /// Appended to the source link's semantics label ("opens in a new tab").
  final String newTab;
}

/// The story of a closed round (A11.2): a title, a short preview of the
/// story and, when it is cut, "Read more" (the whole text in a dialog); a
/// "Source" link when the story has one. The text is shown as PLAIN text:
/// nothing in it is interpreted (no HTML, no Markdown, no links).
///
/// The card's height is known in advance ([measureHeight]) so the round
/// result can keep its no-scroll layout.
class StoryCard extends StatelessWidget {
  const StoryCard({
    super.key,
    required this.labels,
    required this.text,
    this.onOpenSource,
    this.density = CardDensity.normal,
    this.previewLines,
    this.fullText = false,
  });

  final StoryLabels labels;

  /// The story in the player's language (plain text).
  final String text;

  /// Opens the story's source in a new tab; null = no source link.
  final VoidCallback? onOpenSource;
  final CardDensity density;

  /// Lines of the preview; default 3 (2 from [CardDensity.tight] on).
  final int? previewLines;

  /// The whole text, no preview and no "Read more" (Game Over table, where
  /// the story is opened on purpose).
  final bool fullText;

  int get _lines => previewLines ?? linesFor(density);

  static int linesFor(CardDensity density) => density.isTight ? 2 : 3;

  static EdgeInsets _padding(CardDensity d) => d.isTight
      ? EdgeInsets.symmetric(
          vertical: AppSpacing.s12,
          horizontal: d.cardPadding,
        )
      : const EdgeInsets.symmetric(
          vertical: AppSpacing.s18,
          horizontal: AppSpacing.s20,
        );

  static double _headGap(CardDensity d) =>
      d.isTight ? AppSpacing.s8 : AppSpacing.s12;

  static TextStyle get _titleStyle =>
      AppTextStyles.body.copyWith(fontWeight: FontWeight.w700);

  /// Height of a [StoryLink] row: its text plus the vertical padding, at
  /// least the touch target.
  static double _linkHeight(BuildContext context, String label) {
    final p = _painter(context, label, StoryLink.textStyle, double.infinity);
    final h = p.height + 2 * AppSpacing.s12;
    p.dispose();
    return h < AppSizes.minTouchTarget ? AppSizes.minTouchTarget : h;
  }

  static TextStyle get _bodyStyle =>
      AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary);

  static TextPainter _painter(
    BuildContext context,
    String text,
    TextStyle style,
    double width, {
    int? maxLines,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: TextDirection.ltr,
    maxLines: maxLines,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: width < 1 ? 1 : width);

  /// Whether [text] needs more than [lines] lines at [width].
  static bool isCut(
    BuildContext context,
    String text,
    double width,
    int lines,
  ) {
    final p = _painter(context, text, _bodyStyle, width, maxLines: lines);
    final cut = p.didExceedMaxLines;
    p.dispose();
    return cut;
  }

  /// Height of the card at [width] (same styles, paddings and line limit as
  /// the widget).
  static double measureHeight(
    BuildContext context, {
    required StoryLabels labels,
    required String text,
    required bool hasSource,
    required double width,
    CardDensity density = CardDensity.normal,
    int? previewLines,
  }) {
    final lines = previewLines ?? linesFor(density);
    final pad = _padding(density);
    final inner = width - pad.horizontal - 2 * AppSizes.borderWidth;
    final head = _painter(context, labels.title, _titleStyle, inner);
    final body = _painter(context, text, _bodyStyle, inner, maxLines: lines);
    final hasActions = hasSource || body.didExceedMaxLines;
    final h =
        pad.vertical +
        2 * AppSizes.borderWidth +
        head.height +
        _headGap(density) +
        body.height +
        (hasActions ? AppSpacing.s4 + _linkHeight(context, labels.source) : 0);
    head.dispose();
    body.dispose();
    return h;
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const ValueKey('story-card'),
      padding: _padding(density),
      child: LayoutBuilder(
        builder: (context, box) {
          final cut = !fullText && isCut(context, text, box.maxWidth, _lines);
          final hasActions = cut || onOpenSource != null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(labels.title, style: _titleStyle),
              ),
              SizedBox(height: _headGap(density)),
              Text(
                text,
                key: const ValueKey('story-text'),
                maxLines: fullText ? null : _lines,
                overflow: fullText ? null : TextOverflow.ellipsis,
                style: _bodyStyle,
                // The whole story for screen readers, even when cut.
                semanticsLabel: text,
              ),
              if (hasActions) ...[
                const SizedBox(height: AppSpacing.s4),
                Wrap(
                  spacing: AppSpacing.s12,
                  children: [
                    if (cut)
                      StoryLink(
                        key: const ValueKey('story-read-more'),
                        label: labels.readMore,
                        semanticLabel: labels.readMore,
                        onTap: () => showStoryDialog(
                          context,
                          labels: labels,
                          text: text,
                          onOpenSource: onOpenSource,
                        ),
                      ),
                    if (onOpenSource != null)
                      StoryLink(
                        key: const ValueKey('story-source'),
                        label: labels.source,
                        semanticLabel: '${labels.source}, ${labels.newTab}',
                        onTap: onOpenSource!,
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A text link of the story card (44 px touch target, keyboard focus ring).
class StoryLink extends StatelessWidget {
  const StoryLink({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  /// Text style of the link (colour aside), shared with the measurement.
  static TextStyle get textStyle =>
      AppTextStyles.bodySmall.copyWith(fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    return InteractiveSurface(
      semanticLabel: semanticLabel,
      onTap: onTap,
      role: SurfaceRole.link,
      radius: AppRadius.small,
      focusRingInset: const EdgeInsets.symmetric(vertical: 10),
      builder: (context, hovered) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
        child: Text(
          label,
          style: textStyle.copyWith(
            color: hovered ? AppColors.textPrimary : AppColors.accentText,
            decoration: TextDecoration.underline,
            decorationColor: hovered
                ? AppColors.textPrimary
                : AppColors.accentText,
          ),
        ),
      ),
    );
  }
}

/// The whole story in a dialog (scrolls inside; Esc and the close button
/// close it, focus returns to where it was).
Future<void> showStoryDialog(
  BuildContext context, {
  required StoryLabels labels,
  required String text,
  VoidCallback? onOpenSource,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        _StoryDialog(labels: labels, text: text, onOpenSource: onOpenSource),
  );
}

class _StoryDialog extends StatefulWidget {
  const _StoryDialog({
    required this.labels,
    required this.text,
    required this.onOpenSource,
  });

  final StoryLabels labels;
  final String text;
  final VoidCallback? onOpenSource;

  @override
  State<_StoryDialog> createState() => _StoryDialogState();
}

class _StoryDialogState extends State<_StoryDialog> {
  /// Shared by the scrollbar and its scroll view (A12.4d). Without it the
  /// scrollbar uses the route's primary controller, which a scroll view does
  /// not attach to on desktop browsers.
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    final onOpenSource = widget.onOpenSource;
    return Dialog(
      key: const ValueKey('story-dialog'),
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(
          width: AppSizes.borderWidth,
          color: AppColors.borderStrong,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppSizes.storyDialogMaxWidth,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  labels.title,
                  style: AppTextStyles.title1.copyWith(fontSize: 26),
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Flexible(
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  // Only this scrollbar, not the platform's own on top.
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context)
                        .copyWith(scrollbars: false),
                    child: SingleChildScrollView(
                      key: const ValueKey('story-dialog-scroll'),
                      controller: _scroll,
                      padding: const EdgeInsets.only(right: AppSpacing.s12),
                      child: Text(
                        widget.text,
                        key: const ValueKey('story-dialog-text'),
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.s12,
                runSpacing: AppSpacing.s8,
                children: [
                  if (onOpenSource != null)
                    StoryLink(
                      key: const ValueKey('story-dialog-source'),
                      label: labels.source,
                      semanticLabel: '${labels.source}, ${labels.newTab}',
                      onTap: onOpenSource,
                    ),
                  AppButton(
                    key: const ValueKey('story-dialog-close'),
                    label: labels.close,
                    onPressed: () => Navigator.of(context).pop(),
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
