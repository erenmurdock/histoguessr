import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_sizes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/fade_slide_in.dart';
import '../../core/widgets/hint_card_tile.dart';
import '../../core/widgets/input_modality.dart';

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

/// The revealed hints while guessing: a compact list in the right column,
/// under the "Hint / Submit" button row (a design deviation approved by the
/// user). Each hint is a small card (badge, 13/600 title, 12 body; no text is
/// ever cut), 8 px apart.
///
/// The list lives in the height that is left in the column: it scrolls
/// inside itself (visible scrollbar, keyboard: Tab to focus it, then
/// arrows / Page / Home / End) and jumps to the bottom when a new hint arrives.
class GuessHintsList extends StatefulWidget {
  const GuessHintsList({
    super.key,
    required this.hints,
    required this.semanticTitle,
    this.onOverflow,
    this.enterAfter,
  });

  final List<HintLine> hints;

  /// Cards numbered above this slide in when they first show (opened during
  /// this visit, A12.3); null = only cards added after the list was first
  /// shown.
  final int? enterAfter;

  /// Spoken name of the list.
  final String semanticTitle;

  /// Called after a layout in which the list does not fit its area (it
  /// scrolls): the screen then makes room (see `GuessScreen`).
  final VoidCallback? onOverflow;

  /// Room under the last card inside the scroll area.
  static const double bottomPadding = AppSpacing.s12;

  static const double gap = AppSpacing.s8;

  @override
  State<GuessHintsList> createState() => _GuessHintsListState();
}

class _GuessHintsListState extends State<GuessHintsList> {
  static const double _lineStep = 40;

  final ScrollController _controller = ScrollController();
  final FocusNode _focus = FocusNode(debugLabel: 'hints-list');
  bool _overflowing = false;
  final Map<int, GlobalKey> _tileKeys = {};

  /// Cards that show without sliding in: those already open when the round
  /// came (or, without [GuessHintsList.enterAfter], when the list was first
  /// shown).
  late final Set<int> _initial;

  @override
  void initState() {
    super.initState();
    final after = widget.enterAfter;
    _initial = {
      for (final h in widget.hints)
        if (after == null || h.number <= after) h.number,
    };
    InputModality.attach();
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterLayout(null));
  }

  @override
  void didUpdateWidget(GuessHintsList old) {
    super.didUpdateWidget(old);
    final grew = widget.hints.length > old.hints.length;
    final newest = grew ? widget.hints.last.number : null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterLayout(newest));
  }

  @override
  void dispose() {
    InputModality.detach();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// [newest] = the number of a hint that was just added: the list scrolls
  /// just far enough for that WHOLE card to show (a card taller than the area
  /// shows its top), without pushing the previous card's title away more than
  /// needed. When the card ends the list, the padding under it shows too.
  void _afterLayout(int? newest) {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    // The padding only exists while the list scrolls: judge the content alone.
    final padding = _overflowing ? GuessHintsList.bottomPadding : 0;
    final overflowing = pos.maxScrollExtent - padding > 0.5;
    if (newest != null && overflowing) {
      final tile = _tileKeys[newest]?.currentContext;
      if (tile != null) {
        final box = tile.findRenderObject() as RenderBox?;
        final tall = box != null && box.size.height > pos.viewportDimension - 2;
        Scrollable.ensureVisible(
          tile,
          duration: Duration.zero,
          alignmentPolicy: tall
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
        if (!tall &&
            pos.maxScrollExtent - pos.pixels <= GuessHintsList.bottomPadding) {
          _controller.jumpTo(pos.maxScrollExtent);
        }
      }
    }
    if (overflowing != _overflowing) setState(() => _overflowing = overflowing);
    if (overflowing) widget.onOverflow?.call();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_controller.hasClients) return KeyEventResult.ignored;
    final pos = _controller.position;
    final page = pos.viewportDimension * 0.9;
    final key = event.logicalKey;
    double? target;
    if (key == LogicalKeyboardKey.arrowDown) {
      target = pos.pixels + _lineStep;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      target = pos.pixels - _lineStep;
    } else if (key == LogicalKeyboardKey.pageDown) {
      target = pos.pixels + page;
    } else if (key == LogicalKeyboardKey.pageUp) {
      target = pos.pixels - page;
    } else if (key == LogicalKeyboardKey.home) {
      target = 0;
    } else if (key == LogicalKeyboardKey.end) {
      target = pos.maxScrollExtent;
    }
    if (target == null) return KeyEventResult.ignored;
    _controller.jumpTo(target.clamp(0.0, pos.maxScrollExtent));
    return KeyEventResult.handled;
  }

  Widget _content() {
    final children = <Widget>[];
    for (var i = 0; i < widget.hints.length; i++) {
      final h = widget.hints[i];
      if (i > 0) children.add(const SizedBox(height: GuessHintsList.gap));
      children.add(
        KeyedSubtree(
          key: _tileKeys.putIfAbsent(h.number, GlobalKey.new),
          // A newly opened card slides in (A12.3).
          child: FadeSlideIn(
            enabled: !_initial.contains(h.number),
            from: const Offset(-AppMotion.hintInShift, 0),
            duration: AppMotion.hintIn,
            child: HintCardTile(
              key: ValueKey('hint-${h.number}'),
              number: h.number,
              title: h.title,
              body: h.body,
              semanticLabel: h.semanticLabel,
              compact: true,
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hints.isEmpty) return const SizedBox.shrink();
    final content = Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticTitle,
      child: _content(),
    );
    return Focus(
      focusNode: _focus,
      canRequestFocus: _overflowing,
      onKeyEvent: _onKey,
      child: ListenableBuilder(
        listenable: Listenable.merge([_focus, InputModality.keyboardActive]),
        builder: (context, child) {
          final ring = _focus.hasFocus && InputModality.keyboardActive.value;
          return DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: ring
                  ? Border.all(
                      width: AppSizes.focusRingWidth,
                      color: AppColors.accentText,
                    )
                  : null,
            ),
            child: child,
          );
        },
        child: ScrollbarTheme(
          data: ScrollbarThemeData(
            thumbColor: const WidgetStatePropertyAll(AppColors.borderStrong),
            thickness: const WidgetStatePropertyAll(6),
            radius: const Radius.circular(AppRadius.pill),
          ),
          child: Scrollbar(
            controller: _controller,
            thumbVisibility: _overflowing,
            child: SingleChildScrollView(
              key: const ValueKey('hints-scroll'),
              controller: _controller,
              padding: EdgeInsets.only(
                right: _overflowing ? AppSpacing.s12 : 0,
                bottom: _overflowing ? GuessHintsList.bottomPadding : 0,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
