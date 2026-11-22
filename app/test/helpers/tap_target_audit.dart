import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// One interactive semantics node that is smaller than the minimum.
class SmallTarget {
  const SmallTarget(this.label, this.rect, this.actions);
  final String label;
  final Rect rect;
  final String actions;

  @override
  String toString() =>
      '"$label" ${rect.width.toStringAsFixed(1)}x${rect.height.toStringAsFixed(1)} '
      'at ${rect.topLeft} ($actions)';
}

const _interactive = [
  SemanticsAction.tap,
  SemanticsAction.longPress,
  SemanticsAction.increase,
  SemanticsAction.decrease,
  SemanticsAction.setText,
];

/// Walks the semantics tree and returns every node that can be tapped /
/// adjusted / typed into whose on-screen box is smaller than [min] in either
/// direction. Covers EVERY interactive widget (our InteractiveSurface, raw
/// GestureDetector / InkWell, text fields, sliders, check boxes, menu items),
/// because they all end up as semantics actions. Needs
/// `tester.ensureSemantics()`. (Flutter's own `iOSTapTargetGuideline` was
/// tried and does not flag small raw widgets in this setup, so it is not
/// used.)
List<SmallTarget> smallTapTargets(WidgetTester tester, {double min = 44}) {
  // The semantics owner hangs on the (deprecated) binding pipeline owner;
  // the root owner's one is null in widget tests.
  // ignore: deprecated_member_use
  final owner = tester.binding.pipelineOwner.semanticsOwner;
  final root = owner?.rootSemanticsNode;
  if (root == null) {
    throw StateError('No semantics tree: call tester.ensureSemantics() first.');
  }
  final ratio = tester.view.devicePixelRatio;
  final found = <SmallTarget>[];

  void visit(SemanticsNode node, Matrix4 parent) {
    final transform = node.transform == null
        ? parent
        : parent.multiplied(node.transform!);
    if (!node.isMergedIntoParent) {
      final data = node.getSemanticsData();
      final actions = [
        for (final a in _interactive)
          if (data.hasAction(a)) a.name,
      ];
      if (actions.isNotEmpty && !data.flagsCollection.isHidden) {
        final r = MatrixUtils.transformRect(transform, node.rect);
        final w = r.width / ratio;
        final h = r.height / ratio;
        // A semantics box is cut to its scroll viewport / clip: a node whose
        // short side ends exactly on the clip edge is only partly visible
        // (reachable by scrolling), not a small target.
        final clip = node.parentPaintClipRect;
        final r0 = node.rect;
        const e = 0.01;
        final clippedV =
            clip != null &&
            r0.height < min * ratio - e &&
            (r0.bottom >= clip.bottom - e || r0.top <= clip.top + e);
        final clippedH =
            clip != null &&
            r0.width < min * ratio - e &&
            (r0.right >= clip.right - e || r0.left <= clip.left + e);
        final tooSmall =
            (w < min - 0.01 && !clippedH) || (h < min - 0.01 && !clippedV);
        if (tooSmall) {
          found.add(
            SmallTarget(
              data.label.isEmpty ? data.value : data.label,
              Rect.fromLTWH(r.left / ratio, r.top / ratio, w, h),
              actions.join(', '),
            ),
          );
        }
      }
    }
    node.visitChildren((child) {
      visit(child, transform);
      return true;
    });
  }

  visit(root, Matrix4.identity());
  return found;
}
