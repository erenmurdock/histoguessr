import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Side by side at their own widths while all [children] fit on one line;
/// otherwise one below the other, each as wide as the line. The children must
/// fill the width they get (`AppButton.fullWidth`). (Its own render
/// object because the pages measure intrinsic heights, which a
/// [LayoutBuilder] cannot answer.)
class RowOrFilledColumn extends MultiChildRenderObjectWidget {
  const RowOrFilledColumn({
    super.key,
    required this.spacing,
    required super.children,
  });

  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRowOrFilledColumn(spacing, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderRowOrFilledColumn)
      ..spacing = spacing
      ..textDirection = Directionality.of(context);
  }
}

class _ParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderRowOrFilledColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ParentData> {
  _RenderRowOrFilledColumn(this._spacing, this._textDirection);

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ParentData) child.parentData = _ParentData();
  }

  double get _gaps => _spacing * math.max(0, childCount - 1);

  double _lineWidth() => getChildrenAsList().fold(
    _gaps,
    (sum, c) => sum + c.getMaxIntrinsicWidth(double.infinity),
  );

  bool _fits(double width) => _lineWidth() <= width;

  double _height(double width) {
    final children = getChildrenAsList();
    return _fits(width)
        ? children.fold(
            0,
            (h, c) => math.max(
              h,
              c.getMinIntrinsicHeight(c.getMaxIntrinsicWidth(double.infinity)),
            ),
          )
        : children.fold(_gaps, (h, c) => h + c.getMinIntrinsicHeight(width));
  }

  @override
  double computeMinIntrinsicWidth(double height) => getChildrenAsList().fold(
    0,
    (w, c) => math.max(w, c.getMinIntrinsicWidth(double.infinity)),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => _lineWidth();

  @override
  double computeMinIntrinsicHeight(double width) => _height(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _height(width);

  /// Lays the children out with [layoutChild]; [place] gets each offset.
  Size _arrange(
    BoxConstraints constraints,
    ChildLayouter layoutChild, [
    void Function(RenderBox child, Offset offset)? place,
  ]) {
    final width = constraints.maxWidth;
    final row = _fits(width);
    var along = 0.0;
    var height = 0.0;
    for (final child in getChildrenAsList()) {
      final size = layoutChild(
        child,
        BoxConstraints.tightFor(
          width: row ? child.getMaxIntrinsicWidth(double.infinity) : width,
        ),
      );
      if (row) {
        final x = _textDirection == TextDirection.ltr
            ? along
            : width - along - size.width;
        place?.call(child, Offset(x, 0));
        along += size.width + _spacing;
        height = math.max(height, size.height);
      } else {
        place?.call(child, Offset(0, along));
        along += size.height + _spacing;
        height = along - _spacing;
      }
    }
    return constraints.constrain(
      Size(width.isFinite ? width : math.max(0, along - _spacing), height),
    );
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _arrange(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() {
    size = _arrange(
      constraints,
      ChildLayoutHelper.layoutChild,
      (child, offset) => (child.parentData! as _ParentData).offset = offset,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
