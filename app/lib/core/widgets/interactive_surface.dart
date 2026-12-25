import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/app_opacity.dart';
import '../theme/app_sizes.dart';
import 'focus_ring_ground.dart';
import 'input_modality.dart';

enum SurfaceRole { button, link, radio }

/// Outer corner radius of the focus ring: the component radius plus the gap
/// and the ring width, so the ring follows the component's shape.
double focusRingRadius(double componentRadius) =>
    componentRadius + AppSizes.focusRingGap + AppSizes.focusRingWidth;

/// Internal base for every interactive widget: hover, keyboard activation,
/// keyboard-only focus ring, 44x44 minimum hit area and semantics.
///
/// A null [onTap] means the surface is disabled: 40% opacity, no hover,
/// not focusable, not tappable.
class InteractiveSurface extends StatefulWidget {
  const InteractiveSurface({
    super.key,
    required this.builder,
    required this.semanticLabel,
    required this.onTap,
    this.role = SurfaceRole.button,
    this.selected,
    this.radius = 0,
    this.focusRingInset = EdgeInsets.zero,
    this.focusNode,
    this.fill = false,
    this.toggled,
    this.semanticsRole,
    this.dimWhenDisabled = true,
  });

  /// false: the [builder] draws its own disabled look (no 40 % opacity).
  final bool dimWhenDisabled;

  /// Builds the visual. `hovered` is always false while disabled.
  final Widget Function(BuildContext context, bool hovered) builder;
  final String semanticLabel;
  final VoidCallback? onTap;

  /// The content takes the whole given size (a button that fills its card)
  /// instead of its own size in the middle.
  final bool fill;
  final SurfaceRole role;

  /// Selected (button/link) or checked (radio) state; null = not selectable.
  final bool? selected;

  /// Corner radius of the visual, used for the focus ring.
  final double radius;

  /// Shrinks the focus ring relative to the hit area.
  final EdgeInsets focusRingInset;

  /// Optional external focus node (lets a parent move focus here).
  final FocusNode? focusNode;

  /// On/off state of a multi-select toggle (announced as a toggle button);
  /// null = not a toggle. Use instead of [selected].
  final bool? toggled;

  /// Extra ARIA role (e.g. [SemanticsRole.tab] for the mobile guess tabs).
  final SemanticsRole? semanticsRole;

  @override
  State<InteractiveSurface> createState() => _InteractiveSurfaceState();
}

class _InteractiveSurfaceState extends State<InteractiveSurface> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    InputModality.attach();
    InputModality.keyboardActive.addListener(_onModality);
  }

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  @override
  void dispose() {
    InputModality.keyboardActive.removeListener(_onModality);
    InputModality.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    const w = AppSizes.focusRingWidth;
    const gap = AppSizes.focusRingGap;
    const offset = w + gap;
    final inset = widget.focusRingInset;
    final isRadio = widget.role == SurfaceRole.radio;

    Widget content = Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        widget.builder(context, enabled && _hovered),
        // Ring only after keyboard input, like :focus-visible (InputModality).
        if (enabled && _focused && InputModality.keyboardActive.value)
          Positioned(
            key: const ValueKey('focus-ring'),
            left: inset.left - offset,
            top: inset.top - offset,
            right: inset.right - offset,
            bottom: inset.bottom - offset,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    focusRingRadius(widget.radius),
                  ),
                  border: Border.all(
                    color: FocusRingGround.of(context),
                    width: w,
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    content = ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: AppSizes.minTouchTarget,
        minHeight: AppSizes.minTouchTarget,
      ),
      child: widget.fill
          ? content
          : Align(widthFactor: 1, heightFactor: 1, child: content),
    );

    if (!enabled && widget.dimWhenDisabled) {
      content = Opacity(opacity: AppOpacity.disabled, child: content);
    }

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.semanticLabel,
      enabled: enabled,
      button: widget.role == SurfaceRole.button,
      link: widget.role == SurfaceRole.link,
      inMutuallyExclusiveGroup: isRadio ? true : null,
      checked: isRadio ? (widget.selected ?? false) : null,
      selected: isRadio ? null : widget.selected,
      toggled: widget.toggled,
      role: widget.semanticsRole ?? SemanticsRole.none,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: content,
        ),
      ),
    );
  }
}
