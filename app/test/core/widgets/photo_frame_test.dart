import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_colors.dart';
import 'package:histoguessr/core/widgets/photo_frame.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'test_helpers.dart';

class _FailingImage extends ImageProvider<_FailingImage> {
  const _FailingImage();

  @override
  Future<_FailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _FailingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    Future<ImageInfo>.error(Exception('load failed')),
  );
}

void main() {
  final root = find.byType(PhotoFrame);

  testWidgets('default aspect ratio is 3/2', (tester) async {
    await pumpApp(tester, const SizedBox(width: 300, child: PhotoFrame()));
    expect(
      tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio,
      3 / 2,
    );
    final size = tester.getSize(root);
    expect(size.width / size.height, closeTo(1.5, 0.001));
  });

  testWidgets('custom aspect ratio', (tester) async {
    await pumpApp(
      tester,
      const SizedBox(width: 300, child: PhotoFrame(aspectRatio: 1)),
    );
    expect(tester.getSize(root), const Size(300, 300));
  });

  testWidgets('frame style: radius 14, 1px border, surfaceRaised, clipped', (
    tester,
  ) async {
    await pumpApp(tester, const SizedBox(width: 300, child: PhotoFrame()));
    final c = firstContainer(tester, root);
    final d = c.decoration! as BoxDecoration;
    expect(d.color, AppColors.surfaceRaised);
    expect(d.borderRadius, BorderRadius.circular(14));
    expect(borderColorOf(d), AppColors.border);
    expect((d.border! as Border).top.width, 1);
    expect(c.clipBehavior, Clip.antiAlias);
  });

  testWidgets('topLeft and bottomRight slots sit 14px inside the corners', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const SizedBox(
        width: 300,
        child: PhotoFrame(
          topLeft: SizedBox(key: ValueKey('tl'), width: 20, height: 20),
          bottomRight: SizedBox(key: ValueKey('br'), width: 20, height: 20),
        ),
      ),
    );
    final frame = tester.getRect(root);
    final tl = tester.getRect(find.byKey(const ValueKey('tl')));
    final br = tester.getRect(find.byKey(const ValueKey('br')));
    // Inside the 1px border.
    expect(tl.left - frame.left, 15);
    expect(tl.top - frame.top, 15);
    expect(frame.right - br.right, 15);
    expect(frame.bottom - br.bottom, 15);
  });

  testWidgets('caption: gradient from background 94% to transparent, padding', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const SizedBox(
        width: 300,
        child: PhotoFrame(caption: Text('cap', key: ValueKey('cap'))),
      ),
    );
    final captionBox = tester.widget<Container>(
      find
          .ancestor(of: find.text('cap'), matching: find.byType(Container))
          .first,
    );
    expect(captionBox.padding, const EdgeInsets.fromLTRB(20, 48, 20, 18));
    final gradient =
        (captionBox.decoration! as BoxDecoration).gradient! as LinearGradient;
    expect(gradient.colors.first, AppColors.background.withValues(alpha: 0.94));
    expect(gradient.colors.last.a, 0);
    // Sits at the bottom of the frame.
    expect(
      tester.getRect(find.text('cap')).bottom,
      lessThan(tester.getRect(root).bottom),
    );
  });

  testWidgets('shows its child', (tester) async {
    await pumpApp(
      tester,
      const SizedBox(width: 300, child: PhotoFrame(child: Text('content'))),
    );
    expect(find.text('content'), findsOneWidget);
  });

  testWidgets('image error shows a centered muted image-off icon', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const SizedBox(width: 300, child: PhotoFrame(image: _FailingImage())),
    );
    await tester.pump();
    await tester.pump();
    final icon = tester.widget<Icon>(find.byType(Icon));
    expect(icon.icon, LucideIcons.imageOff);
    expect(icon.color, AppColors.textMuted);
    expect(
      tester.getCenter(find.byType(Icon)).dx,
      closeTo(tester.getCenter(root).dx, 0.5),
    );
  });

  testWidgets('image and child together are rejected', (tester) async {
    expect(
      () => PhotoFrame(image: const _FailingImage(), child: const SizedBox()),
      throwsAssertionError,
    );
  });
}
