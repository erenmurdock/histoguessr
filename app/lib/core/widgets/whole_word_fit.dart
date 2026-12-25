import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// What one label needs so that none of its words is broken: the width of its
/// longest word at full size, and the smallest scale it may be drawn at.
@immutable
class WordFit {
  const WordFit({
    required this.wordWidth,
    required this.minScale,
    this.ratio = 1,
    this.inset = 0,
  });

  final double wordWidth;
  final double minScale;

  /// For a label in a cell of another width: its cell pitch divided by ours,
  /// and the part of a pitch (gap, padding, border) no text can use.
  final double ratio;
  final double inset;

  /// The space this label has when ours has [width].
  double space(double width) =>
      ratio == 1 ? width : (width + inset) * ratio - inset;

  @override
  bool operator ==(Object other) =>
      other is WordFit &&
      other.wordWidth == wordWidth &&
      other.minScale == minScale &&
      other.ratio == ratio &&
      other.inset == inset;

  @override
  int get hashCode => Object.hash(wordWidth, minScale, ratio, inset);
}

/// Width of the longest space-separated word of [text], as a [Text] with
/// [style] would draw it here.
double longestWordWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );
  final merged = DefaultTextStyle.of(context).style.merge(style);
  var widest = 0.0;
  for (final word in text.split(' ')) {
    painter
      ..text = TextSpan(text: word, style: merged)
      ..layout();
    widest = math.max(widest, painter.width);
  }
  painter.dispose();
  // Whole pixels: rounding must never push the last letter to a new line.
  return widest.ceilToDouble();
}

/// Draws [child] (a text) smaller when a word of [fits] is wider than the
/// space, so lines break at spaces only. Boxes that share the same labels in
/// [fits] get the same scale. Unlike a LayoutBuilder it can be
/// measured by an IntrinsicHeight above it.
class WholeWordFit extends SingleChildRenderObjectWidget {
  const WholeWordFit({super.key, required this.fits, required Widget child})
    : super(child: child);

  final List<WordFit> fits;

  @override
  RenderWholeWordFit createRenderObject(BuildContext context) =>
      RenderWholeWordFit(fits);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderWholeWordFit renderObject,
  ) => renderObject.fits = fits;
}

class RenderWholeWordFit extends RenderProxyBox {
  RenderWholeWordFit(this._fits);

  List<WordFit> _fits;
  set fits(List<WordFit> value) {
    _fits = value;
    markNeedsLayout();
  }

  /// The scale of the last layout.
  double get scale => _scale;
  double _scale = 1;

  double _scaleFor(double width) {
    if (!width.isFinite) return 1;
    var scale = 1.0;
    for (final fit in _fits) {
      final space = fit.space(width);
      if (fit.wordWidth > space) {
        scale = math.min(scale, math.max(fit.minScale, space / fit.wordWidth));
      }
    }
    return scale;
  }

  BoxConstraints _inner(BoxConstraints c, double scale) =>
      BoxConstraints(maxWidth: c.maxWidth / scale);

  @override
  double computeMinIntrinsicHeight(double width) => _height(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _height(width);

  double _height(double width) {
    final scale = _scaleFor(width);
    return (child?.getMaxIntrinsicHeight(width / scale) ?? 0) * scale;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final scale = _scaleFor(constraints.maxWidth);
    final size = child?.getDryLayout(_inner(constraints, scale)) ?? Size.zero;
    return constraints.constrain(size * scale);
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final scale = _scaleFor(constraints.maxWidth);
    final y = child?.getDryBaseline(_inner(constraints, scale), baseline);
    return y == null ? null : y * scale;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) {
    final y = child?.getDistanceToActualBaseline(baseline);
    return y == null ? null : y * _scale;
  }

  @override
  void performLayout() {
    _scale = _scaleFor(constraints.maxWidth);
    child?.layout(_inner(constraints, _scale), parentUsesSize: true);
    size = constraints.constrain((child?.size ?? Size.zero) * _scale);
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
    } else {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform,
        super.paint,
        oldLayer: layer is TransformLayer ? layer! as TransformLayer : null,
      );
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );
}
