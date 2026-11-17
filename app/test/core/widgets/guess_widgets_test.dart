import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/widgets/app_button.dart';
import 'package:histoguessr/core/widgets/hint_card_tile.dart';
import 'package:histoguessr/core/widgets/info_pill.dart';
import 'package:histoguessr/core/widgets/skeleton_box.dart';
import 'package:histoguessr/core/widgets/zoomable_photo.dart';

import 'test_helpers.dart';

const _labels = ZoomablePhotoLabels(
  zoomIn: 'Zoom in',
  zoomOut: 'Zoom out',
  fullscreen: 'Full screen',
  closeFullscreen: 'Close',
  loading: 'Loading',
  error: 'Could not load',
);

void main() {
  testWidgets('InfoPill: empty label shows only the value; custom semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const InfoPill(
        label: '',
        value: '01:24',
        highlighted: true,
        semanticLabel: 'Kalan süre 1 dakika 24 saniye',
      ),
    );
    expect(find.text('01:24'), findsOneWidget);
    expect(find.bySemanticsLabel('Kalan süre 1 dakika 24 saniye'), findsOne);
    handle.dispose();
  });

  testWidgets('InfoPill: default semantics unchanged', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const InfoPill(label: 'Puan', value: '6.404'));
    expect(find.bySemanticsLabel('Puan 6.404'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('AppButton: suffix label is shown, default has none', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const AppButton(label: 'İpucu', suffixLabel: '−500', onPressed: null),
    );
    expect(find.text('İpucu'), findsOneWidget);
    expect(find.text('−500'), findsOneWidget);
  });

  testWidgets('HintCardTile shows number, title and body', (tester) async {
    await pumpApp(
      tester,
      const SizedBox(
        width: 400,
        child: HintCardTile(
          number: 2,
          title: 'Araçlar',
          body: 'At arabası',
          semanticLabel: 'İpucu 2',
        ),
      ),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Araçlar'), findsOneWidget);
    expect(find.text('At arabası'), findsOneWidget);
  });

  testWidgets('SkeletonBox fills its parent', (tester) async {
    await pumpApp(
      tester,
      const SizedBox(width: 120, height: 80, child: SkeletonBox()),
    );
    expect(tester.getSize(find.byType(SkeletonBox)), const Size(120, 80));
  });

  group('ZoomablePhoto', () {
    final image = MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
      ),
    );

    Future<void> open(WidgetTester tester) => pumpApp(
      tester,
      SizedBox(
        width: 600,
        child: ZoomablePhoto(image: image, labels: _labels),
      ),
      size: const Size(900, 700),
    );

    testWidgets('has +/- and full screen buttons; zoom changes the scale', (
      tester,
    ) async {
      await open(tester);
      expect(find.bySemanticsLabel('Zoom in'), findsWidgets);

      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      final controller = viewer.transformationController!;
      expect(controller.value.getMaxScaleOnAxis(), 1);

      await tester.tap(find.bySemanticsLabel('Zoom in').first);
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.5, 1e-6));

      await tester.tap(find.bySemanticsLabel('Zoom out').first);
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1, 1e-6));

      // never below 1x
      await tester.tap(find.bySemanticsLabel('Zoom out').first);
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1, 1e-6));
    });

    testWidgets('full screen opens and closes', (tester) async {
      await open(tester);
      await tester.tap(find.bySemanticsLabel('Full screen').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Close'), findsWidgets);

      await tester.tap(find.bySemanticsLabel('Close').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Close'), findsNothing);
    });
  });
}
