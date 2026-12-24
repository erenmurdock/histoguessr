import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_motion.dart';
import '../theme/app_sizes.dart';

/// The enlarged map of the desktop guess screen (A12.2): it opens from the
/// map's place in the side column ([from]) to the left, over the photo
/// ([to]), and closes back the same way. Esc asks to close it.
///
/// The map ([child]) is laid out at the [to] size for the whole animation
/// (aligned to the bottom-right corner, clipped): MapLibre resizes once
/// when it moves in, never on every frame. With reduced motion there is no
/// animation. Put it in a `Positioned.fill` over the page.
class EnlargedMapFrame extends StatefulWidget {
  const EnlargedMapFrame({
    super.key,
    required this.from,
    required this.to,
    required this.child,
    required this.closing,
    required this.onClosed,
    required this.onEscape,
    this.semanticLabel,
  });

  /// Where the map sits in the side column and where it opens to, in the
  /// coordinates of the Stack holding this frame.
  final Rect from;
  final Rect to;
  final Widget child;

  /// true: animate back to [from], then [onClosed].
  final bool closing;
  final VoidCallback onClosed;
  final VoidCallback onEscape;
  final String? semanticLabel;

  @override
  State<EnlargedMapFrame> createState() => _EnlargedMapFrameState();
}

class _EnlargedMapFrameState extends State<EnlargedMapFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: AppMotion.mapEnlarge,
  );

  @override
  void initState() {
    super.initState();
    _anim.addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_anim.status == AnimationStatus.dismissed && !widget.closing) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _anim.value = 1;
      } else {
        _anim.forward();
      }
    }
  }

  @override
  void didUpdateWidget(EnlargedMapFrame old) {
    super.didUpdateWidget(old);
    if (widget.closing && !old.closing) {
      if (MediaQuery.disableAnimationsOf(context) || _anim.value == 0) {
        _anim.value = 0;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onClosed();
        });
      } else {
        _anim.reverse();
      }
    } else if (!widget.closing && old.closing) {
      _anim.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && widget.closing) {
      widget.onClosed();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onEscape();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final to = widget.to;
    // The map's own layout size never changes while the clip animates.
    final map = SizedBox(
      width: to.width,
      height: to.height,
      child: widget.child,
    );
    return AnimatedBuilder(
      animation: _anim,
      child: map,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_anim.value);
        final rect = Rect.lerp(widget.from, to, t)!;
        // Fills the Stack (the caller wraps it in Positioned.fill); only the
        // map's rectangle takes pointer events.
        return CustomSingleChildLayout(
          delegate: _RectLayout(rect),
          child: Focus(
            key: const ValueKey('enlarged-map'),
            // On opening the focus moves into the map (Esc works at once).
            autofocus: true,
            onKeyEvent: _onKey,
            child: Semantics(
              container: true,
              label: widget.semanticLabel,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(
                    width: AppSizes.photoFrameBorder,
                    color: AppColors.surface,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: OverflowBox(
                    alignment: Alignment.bottomRight,
                    minWidth: to.width,
                    maxWidth: to.width,
                    minHeight: to.height,
                    maxHeight: to.height,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RectLayout extends SingleChildLayoutDelegate {
  const _RectLayout(this.rect);

  final Rect rect;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(rect.size);

  @override
  Offset getPositionForChild(Size size, Size childSize) => rect.topLeft;

  @override
  bool shouldRelayout(_RectLayout oldDelegate) => oldDelegate.rect != rect;
}
