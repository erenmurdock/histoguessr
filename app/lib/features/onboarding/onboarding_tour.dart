import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_opacity.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../l10n/app_localizations.dart';
import 'onboarding_steps.dart';

/// First-game tour (A11.0b): a dimmed layer with a spotlight on the step's
/// real widget and a card with the step's text. Purely visual: it never calls
/// the game controller or the server. [onClose] is called for "Skip", "Start"
/// and Esc; the caller removes the overlay.
///
/// Keyboard: Esc = skip, Enter / right arrow = next, left arrow = back;
/// focus stays inside (a [FocusScope]). When a step's widget is not visible
/// (narrow screen, inactive tab, enlarged map) the card sits in the middle.
class OnboardingTourOverlay extends StatefulWidget {
  const OnboardingTourOverlay({
    super.key,
    required this.steps,
    required this.onClose,
  });

  final List<TourStep> steps;
  final VoidCallback onClose;

  @override
  State<OnboardingTourOverlay> createState() => _OnboardingTourOverlayState();
}

class _OnboardingTourOverlayState extends State<OnboardingTourOverlay> {
  int _index = 0;
  Rect? _rect;
  final FocusNode _primaryFocus = FocusNode(debugLabel: 'tour-primary');
  final GlobalKey _boxKey = GlobalKey(debugLabel: 'tour-box');

  bool get _isLast => _index == widget.steps.length - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _afterFrame(focus: true),
    );
  }

  @override
  void dispose() {
    _primaryFocus.dispose();
    super.dispose();
  }

  void _afterFrame({bool focus = false}) {
    if (!mounted) return;
    final box = _boxKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.attached && box.hasSize) {
      final rect = tourTargetRect(widget.steps[_index].target, box);
      if (rect != _rect) setState(() => _rect = rect);
    }
    if (focus) _primaryFocus.requestFocus();
  }

  void _go(int index) {
    if (index < 0 || index >= widget.steps.length) return;
    setState(() => _index = index);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _afterFrame(focus: true),
    );
  }

  void _next() => _isLast ? widget.onClose() : _go(_index + 1);

  void _back() => _go(_index - 1);

  @override
  Widget build(BuildContext context) {
    // Re-measure after every build (window resize, layout moves). setState
    // happens only when the rectangle changed, so this settles.
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterFrame());
    final l = AppLocalizations.of(context);
    final step = widget.steps[_index];
    final total = widget.steps.length;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final viewport = MediaQuery.sizeOf(context);
    final available = viewport.width - 2 * AppSpacing.s16;
    final cardWidth = available < AppSizes.tourCardMaxWidth
        ? available
        : AppSizes.tourCardMaxWidth;
    final spot = _rect?.inflate(AppSizes.tourSpotlightPadding);

    final card = _TourCard(
      width: cardWidth,
      stepText: l.tourStepOf(_index + 1, total),
      title: step.title,
      body: step.body,
      semanticLabel: l.tourStepSemantic(
        _index + 1,
        total,
        step.title,
        step.body,
      ),
      backLabel: _index == 0 ? null : l.tourBack,
      onBack: _index == 0 ? null : _back,
      nextLabel: _isLast ? l.tourStart : l.tourNext,
      onNext: _next,
      skipLabel: l.tourSkip,
      onSkip: widget.onClose,
      primaryFocus: _primaryFocus,
    );

    return BlockSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: FocusScope(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
              const SingleActivator(LogicalKeyboardKey.arrowRight): _next,
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
                if (_index > 0) _back();
              },
            },
            child: SizedBox.expand(
              key: _boxKey,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Swallows every tap (also over the map's platform view).
                  PointerInterceptor(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: ExcludeSemantics(
                        child: reduce || spot == null
                            ? CustomPaint(painter: _ScrimPainter(spot))
                            : TweenAnimationBuilder<Rect?>(
                                tween: RectTween(end: spot),
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutCubic,
                                builder: (context, rect, _) =>
                                    CustomPaint(painter: _ScrimPainter(rect)),
                              ),
                      ),
                    ),
                  ),
                  CustomSingleChildLayout(
                    delegate: _CardLayout(target: spot),
                    child: PointerInterceptor(child: card),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardLayout extends SingleChildLayoutDelegate {
  const _CardLayout({required this.target});

  final Rect? target;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => tourCardOffset(
    viewport: size,
    card: childSize,
    target: target,
    gap: AppSpacing.s16,
    margin: AppSpacing.s16,
  );

  @override
  bool shouldRelayout(_CardLayout old) => old.target != target;
}

/// The dimmed layer with a rounded hole around [hole] and an accent outline.
class _ScrimPainter extends CustomPainter {
  const _ScrimPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final scrim = Paint()
      ..color = AppColors.scrim.withValues(alpha: AppOpacity.overlay);
    final full = Path()..addRect(Offset.zero & size);
    final h = hole;
    if (h == null) {
      canvas.drawPath(full, scrim);
      return;
    }
    final rrect = RRect.fromRectAndRadius(
      h,
      const Radius.circular(AppRadius.card),
    );
    canvas.drawPath(
      Path.combine(PathOperation.difference, full, Path()..addRRect(rrect)),
      scrim,
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppSizes.focusRingWidth
        ..color = AppColors.accent,
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole;
}

class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.width,
    required this.stepText,
    required this.title,
    required this.body,
    required this.semanticLabel,
    required this.backLabel,
    required this.onBack,
    required this.nextLabel,
    required this.onNext,
    required this.skipLabel,
    required this.onSkip,
    required this.primaryFocus,
  });

  final double width;
  final String stepText;
  final String title;
  final String body;
  final String semanticLabel;
  final String? backLabel;
  final VoidCallback? onBack;
  final String nextLabel;
  final VoidCallback onNext;
  final String skipLabel;
  final VoidCallback onSkip;
  final FocusNode primaryFocus;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AppCard(
        key: const ValueKey('tour-card'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              label: semanticLabel,
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stepText,
                      key: const ValueKey('tour-step'),
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.accentText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s6),
                    Text(
                      title,
                      key: const ValueKey('tour-title'),
                      style: AppTextStyles.label.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s6),
                    Text(
                      body,
                      key: const ValueKey('tour-body'),
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            Row(
              children: [
                if (backLabel != null) ...[
                  AppButton(
                    key: const ValueKey('tour-back'),
                    label: backLabel!,
                    onPressed: onBack,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.small,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                ],
                Expanded(
                  child: AppButton(
                    key: const ValueKey('tour-next'),
                    label: nextLabel,
                    onPressed: onNext,
                    size: AppButtonSize.small,
                    focusNode: primaryFocus,
                    fullWidth: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s4),
            Align(
              alignment: Alignment.center,
              child: AppButton(
                key: const ValueKey('tour-skip'),
                label: skipLabel,
                onPressed: onSkip,
                variant: AppButtonVariant.text,
                size: AppButtonSize.small,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
