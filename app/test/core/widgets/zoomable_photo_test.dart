import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/zoomable_photo.dart';

const _labels = ZoomablePhotoLabels(
  zoomIn: 'Yakınlaştır',
  zoomOut: 'Uzaklaştır',
  fullscreen: 'Tam ekran',
  closeFullscreen: 'Kapat',
  loading: 'Yükleniyor',
  error: 'Hata',
);

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            height: 200,
            child: ZoomablePhoto(image: MemoryImage(_png), labels: _labels),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

TransformationController _controller(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer))
    .transformationController!;

Finder _button(String label) => find.byWidgetPredicate(
  (w) =>
      w.runtimeType.toString() == 'AppIconButton' &&
      (w as dynamic).semanticLabel == label,
);

/// The photo covers the whole frame: no gap at any edge.
void _expectCovers(Matrix4 m, Size size) {
  final s = m.getMaxScaleOnAxis();
  final t = m.getTranslation();
  expect(t.x, lessThanOrEqualTo(0.0001), reason: 'gap at the left');
  expect(t.y, lessThanOrEqualTo(0.0001), reason: 'gap at the top');
  expect(
    t.x + size.width * s,
    greaterThanOrEqualTo(size.width - 0.0001),
    reason: 'gap at the right',
  );
  expect(
    t.y + size.height * s,
    greaterThanOrEqualTo(size.height - 0.0001),
    reason: 'gap at the bottom',
  );
}

void main() {
  const size = Size(300, 200);

  testWidgets('zoom in, drag, zoom out: no gaps, identity back at 1x', (
    tester,
  ) async {
    await _pump(tester);
    final c = _controller(tester);

    for (var i = 0; i < 3; i++) {
      await tester.tap(_button('Yakınlaştır'));
      await tester.pump();
    }
    expect(c.value.getMaxScaleOnAxis(), greaterThan(3));
    _expectCovers(c.value, size);

    // drag to the bottom right corner of the scene
    await tester.drag(find.byType(InteractiveViewer), const Offset(-250, -150));
    await tester.pump();
    _expectCovers(c.value, size);

    var guard = 0;
    while (c.value.getMaxScaleOnAxis() > 1.0001 && guard++ < 10) {
      await tester.tap(_button('Uzaklaştır'));
      await tester.pump();
      _expectCovers(c.value, size); // every intermediate scale
    }
    expect(c.value, Matrix4.identity(), reason: 'exactly centred at 1x');
  });

  testWidgets('buttons zoom around the centre of the visible area', (
    tester,
  ) async {
    await _pump(tester);
    final c = _controller(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(_button('Yakınlaştır'));
      await tester.pump();
    }
    await tester.drag(find.byType(InteractiveViewer), const Offset(-60, -40));
    await tester.pump();
    final center = size.center(Offset.zero);
    final before = MatrixUtils.transformPoint(
      Matrix4.inverted(c.value),
      center,
    );
    await tester.tap(_button('Yakınlaştır'));
    await tester.pump();
    final after = MatrixUtils.transformPoint(Matrix4.inverted(c.value), center);
    // the scene point under the centre stays (a clamp at an edge may nudge it)
    expect((after - before).distance, lessThan(size.width * 0.2));
    _expectCovers(c.value, size);
  });

  group('clampZoomTransform / zoomAround (pure)', () {
    test('scale 1 is the exact identity whatever the pan', () {
      final m = Matrix4.identity()..translateByDouble(-37, -12, 0, 1);
      expect(clampZoomTransform(m, size), Matrix4.identity());
    });

    test('the pan is limited to the scene', () {
      final m = Matrix4.identity()
        ..translateByDouble(500, 500, 0, 1)
        ..scaleByDouble(2, 2, 1, 1);
      final c = clampZoomTransform(m, size);
      expect(c.getTranslation().x, 0);
      expect(c.getTranslation().y, 0);
      final far = Matrix4.identity()
        ..translateByDouble(-900, -900, 0, 1)
        ..scaleByDouble(2, 2, 1, 1);
      final f = clampZoomTransform(far, size);
      expect(f.getTranslation().x, -300);
      expect(f.getTranslation().y, -200);
    });

    test('zooming out from a corner walks back to the identity', () {
      var m = Matrix4.identity()
        ..translateByDouble(-1500, -1000, 0, 1)
        ..scaleByDouble(6, 6, 1, 1);
      m = clampZoomTransform(m, size);
      var guard = 0;
      while (m.getMaxScaleOnAxis() > 1.0001 && guard++ < 20) {
        m = zoomAround(m, 1 / 1.5, size.center(Offset.zero), size);
        final s = m.getMaxScaleOnAxis();
        final t = m.getTranslation();
        expect(t.x, greaterThanOrEqualTo(size.width * (1 - s) - 0.001));
        expect(t.x, lessThanOrEqualTo(0.001));
        expect(t.y, greaterThanOrEqualTo(size.height * (1 - s) - 0.001));
      }
      expect(m, Matrix4.identity());
    });
  });
}
